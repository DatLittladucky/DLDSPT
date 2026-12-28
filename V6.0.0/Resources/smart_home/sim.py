"""The simulated house. No UI or networking in here, so it can be tested or redrawn elsewhere."""
import random
import threading
from collections import deque
from datetime import datetime

W, H = 28, 18

# name: (x1, y1, x2, y2), inclusive
ROOMS = {
    "bedroom": (1, 1, 9, 6),
    "bathroom": (11, 1, 16, 6),
    "office": (18, 1, 26, 6),
    "hall": (1, 8, 26, 9),
    "living room": (1, 11, 13, 16),
    "kitchen": (15, 11, 26, 16),
}
DOORWAYS = [(5, 7), (6, 7), (13, 7), (14, 7), (22, 7), (23, 7), (6, 10), (7, 10), (20, 10), (21, 10)]
FURNITURE = {
    "bed": (1, 1, 3, 4),
    "dresser": (8, 1, 9, 2),
    "tub": (11, 1, 12, 3),
    "sink": (16, 1, 16, 2),
    "desk": (20, 1, 24, 2),
    "couch": (1, 13, 2, 16),
    "tv": (6, 16, 9, 16),
    "counter": (17, 16, 26, 16),
    "table": (18, 12, 20, 13),
}
EXTERIOR_DOORS = {"front": (0, 8), "back": (27, 13)}
DOCK = (26, 8)

SPEED = 4.0           # cells per second
DRAIN_PER_CELL = 0.25  # battery %
CHARGE_PER_SEC = 2.0
LOW_BATTERY = 15.0
RESUME_BATTERY = 80.0
BIN_PER_DIRT = 8.0
MOTION_SECONDS = 30.0
OUTDOOR_TEMP = 45.0
MODES = ("heat", "cool", "auto", "off")


class HomeError(Exception):
    """A command the house refused. The message is shown to whoever sent it."""


def cells(rect):
    x1, y1, x2, y2 = rect
    return {(x, y) for x in range(x1, x2 + 1) for y in range(y1, y2 + 1)}


def _number(value, low, high, name):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not low <= value <= high:
        raise HomeError(f"{name} must be a number from {low} to {high}.")
    return value


class Home:
    def __init__(self, seed=None):
        self.lock = threading.RLock()
        self.rng = random.Random(seed)
        self.clock = 0.0
        self.events = deque(maxlen=200)

        blocked = set().union(*(cells(r) for r in FURNITURE.values()))
        self.floor = (set().union(*(cells(r) for r in ROOMS.values())) | set(DOORWAYS)) - blocked

        self.lights = {r: {"on": r in ("hall", "living room"), "brightness": 100} for r in ROOMS}
        self.temp = 68.0
        self.target = 70.0
        self.mode = "heat"
        self.doors = {d: {"open": False, "locked": d == "back"} for d in EXTERIOR_DOORS}
        self.motion = {r: None for r in ROOMS}

        self.dirt = set(self.rng.sample(sorted(self.floor - {DOCK}), 24))
        self.socks = {(7, 5)}

        self.pos = DOCK
        self.state = "docked"
        self.battery = 100.0
        self.bin = 0.0
        self.error = None
        self.job = None            # room name or "all"
        self.todo = set()
        self.total = 0
        self.cleaned = set()
        self.path = []
        self.paused = False        # job waits on the dock for a recharge
        self._steps = 0.0

    # ---------- helpers ----------
    def log(self, text):
        self.events.append({"time": datetime.now().strftime("%H:%M:%S"), "event": text})

    def room_at(self, cell):
        for name, rect in ROOMS.items():
            if cell in cells(rect):
                return name
        return "doorway"

    def _room(self, name):
        key = str(name).strip().lower().replace("_", " ")
        if key not in ROOMS:
            raise HomeError(f"Unknown room '{name}'. Rooms: {', '.join(ROOMS)}.")
        return key

    def _route(self, goals):
        """Shortest path from the roomba to the nearest goal, or None."""
        if self.pos in goals:
            return []
        came, queue = {self.pos: None}, deque([self.pos])
        while queue:
            cur = queue.popleft()
            x, y = cur
            for nxt in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nxt in self.floor and nxt not in came:
                    came[nxt] = cur
                    if nxt in goals:
                        path = [nxt]
                        while came[path[-1]] != self.pos:
                            path.append(came[path[-1]])
                        return path[::-1]
                    queue.append(nxt)
        return None

    # ---------- time ----------
    def tick(self, dt):
        with self.lock:
            self.clock += dt
            self._tick_climate(dt)
            if self.state == "docked":
                self.battery = min(100.0, self.battery + CHARGE_PER_SEC * dt)
                if self.paused and self.battery >= RESUME_BATTERY:
                    self.paused = False
                    self.state = "cleaning"
                    self.log("Roomba recharged and resumed cleaning")
            self._steps += SPEED * dt
            while self._steps >= 1:
                self._steps -= 1
                if self.state in ("cleaning", "returning", "traveling"):
                    self._step()

    def _tick_climate(self, dt):
        leak = 0.01 if any(d["open"] for d in self.doors.values()) else 0.0005
        self.temp += (OUTDOOR_TEMP - self.temp) * leak * dt
        if self.mode in ("heat", "auto") and self.temp < self.target:
            self.temp = min(self.target, self.temp + 0.1 * dt)
        elif self.mode in ("cool", "auto") and self.temp > self.target:
            self.temp = max(self.target, self.temp - 0.1 * dt)

    def _step(self):
        if self.state == "cleaning":
            if self.battery <= LOW_BATTERY:
                self.paused = True
                self._go_home("Battery low, going to recharge")
            else:
                self._clean_here()
                if self.state != "cleaning":
                    return
                if not self.todo:
                    self._finish_job()
                elif not self.path or self.path[-1] not in self.todo:
                    route = self._route(self.todo)
                    if route is None:
                        self.todo.clear()
                        self._finish_job()
                    else:
                        self.path = route
        if not self.path:
            if self.state == "returning":
                self.state = "docked"
                self.log("Roomba docked")
            elif self.state == "traveling":
                self.state = "idle"
                self.log(f"Roomba arrived in the {self.room_at(self.pos)}")
            return
        self.pos = self.path.pop(0)
        self.battery = max(0.0, self.battery - DRAIN_PER_CELL)
        if self.pos in self.socks:
            self._fail("stuck", f"Brush jammed on an object in the {self.room_at(self.pos)}")
        elif self.battery <= 0:
            self._fail("dead", f"Battery empty in the {self.room_at(self.pos)}")
        elif self.state == "cleaning":
            self._clean_here()

    def _clean_here(self):
        if self.pos in self.dirt:
            if self.bin >= 100:
                self.paused = False
                self.error = "Bin full. Empty it before cleaning again."
                self._go_home("Bin full, cleaning stopped")
                return
            self.dirt.discard(self.pos)
            self.bin = min(100.0, self.bin + BIN_PER_DIRT)
        self.todo.discard(self.pos)
        self.cleaned.add(self.pos)

    def _finish_job(self):
        self._go_home(f"Finished cleaning: {self.job}")

    def _go_home(self, why):
        self.log(why)
        self.state = "returning"
        self.path = self._route({DOCK}) or []

    def _fail(self, state, message):
        self.state, self.error, self.path = state, message, []
        self.log(message)

    # ---------- what Claude can do ----------
    COMMANDS = ("home_status", "roomba_status", "roomba_clean", "roomba_go_to", "roomba_stop",
                "roomba_dock", "roomba_map", "set_light", "set_thermostat", "set_lock",
                "get_sensors", "get_events")

    def command(self, name, args=None):
        if name not in self.COMMANDS:
            raise HomeError(f"Unknown command '{name}'.")
        with self.lock:
            try:
                return getattr(self, name)(**(args or {}))
            except TypeError as e:
                raise HomeError(f"Bad arguments for {name}: {e}") from None

    def home_status(self):
        return {
            "roomba": self.roomba_status(),
            "lights": {r: dict(v) for r, v in self.lights.items()},
            "thermostat": {"indoor_f": round(self.temp, 1), "target_f": self.target, "mode": self.mode},
            "doors": {d: dict(v) for d, v in self.doors.items()},
        }

    def roomba_status(self):
        progress = round(100 * (self.total - len(self.todo)) / self.total) if self.total else None
        return {
            "state": self.state,
            "location": self.room_at(self.pos),
            "battery_percent": round(self.battery),
            "bin_percent": round(self.bin),
            "job": self.job,
            "job_progress_percent": progress,
            "will_resume_after_charging": self.paused,
            "error": self.error,
        }

    def _ready(self):
        if self.state in ("stuck", "dead"):
            raise HomeError(f"{self.error}. Someone has to free it by hand.")

    def roomba_clean(self, room="all"):
        self._ready()
        if self.bin >= 100:
            raise HomeError("Bin full. Someone has to empty it first.")
        if self.battery <= LOW_BATTERY:
            raise HomeError(f"Battery too low ({self.battery:.0f}%). Dock it to charge first.")
        everywhere = str(room).strip().lower() == "all"
        name = "all" if everywhere else self._room(room)
        area = self.floor if everywhere else cells(ROOMS[name]) & self.floor
        self.job, self.todo, self.total = name, set(area), len(area)
        self.cleaned, self.path, self.paused, self.error = set(), [], False, None
        self.state = "cleaning"
        self.log(f"Roomba started cleaning: {name}")
        return self.roomba_status()

    def _drop_job(self):
        self.job, self.todo, self.total, self.paused, self.path = None, set(), 0, False, []

    def roomba_go_to(self, room):
        self._ready()
        name = self._room(room)
        x1, y1, x2, y2 = ROOMS[name]
        cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
        goal = min(cells(ROOMS[name]) & self.floor, key=lambda c: (abs(c[0] - cx) + abs(c[1] - cy), c))
        self._drop_job()
        self.error = None
        self.path = self._route({goal}) or []
        self.state = "traveling"
        self.log(f"Roomba sent to the {name}")
        return self.roomba_status()

    def roomba_stop(self):
        self._ready()
        if self.state != "docked":
            self.state = "idle"
        self._drop_job()
        self.log("Roomba stopped")
        return self.roomba_status()

    def roomba_dock(self):
        self._ready()
        self._drop_job()
        if self.state != "docked":
            self._go_home("Roomba returning to dock")
        return self.roomba_status()

    def roomba_map(self):
        rows = []
        for y in range(H):
            row = ""
            for x in range(W):
                c = (x, y)
                row += ("R" if c == self.pos else "D" if c == DOCK else "*" if c in self.cleaned
                        else "." if c in self.floor else "#")
            rows.append(row)
        return {"legend": "R roomba, D dock, * cleaned this job, . floor, # wall or furniture",
                "map": rows, "rooms": {r: {"x": [v[0], v[2]], "y": [v[1], v[3]]} for r, v in ROOMS.items()}}

    def set_light(self, room, on, brightness=None):
        if not isinstance(on, bool):
            raise HomeError("on must be true or false.")
        if brightness is not None:
            _number(brightness, 1, 100, "brightness")
        names = list(ROOMS) if str(room).strip().lower() == "all" else [self._room(room)]
        for n in names:
            self.lights[n]["on"] = on
            if brightness is not None:
                self.lights[n]["brightness"] = brightness
        self.log(f"Lights {'on' if on else 'off'}: {', '.join(names)}")
        return {n: dict(self.lights[n]) for n in names}

    def set_thermostat(self, target_f=None, mode=None):
        if target_f is not None:
            _number(target_f, 50, 85, "target_f")
        if mode is not None and mode not in MODES:
            raise HomeError(f"mode must be one of: {', '.join(MODES)}.")
        if target_f is not None:
            self.target = float(target_f)
        if mode is not None:
            self.mode = mode
        self.log(f"Thermostat set to {self.target:g}F, {self.mode}")
        return self.home_status()["thermostat"]

    def set_lock(self, door, locked):
        key = str(door).strip().lower()
        if key not in self.doors:
            raise HomeError(f"Unknown door '{door}'. Doors: {', '.join(self.doors)}.")
        if not isinstance(locked, bool):
            raise HomeError("locked must be true or false.")
        d = self.doors[key]
        if locked and d["open"]:
            self.log(f"Lock failed: {key} door is open")
            raise HomeError(f"Can't lock the {key} door because it is open.")
        d["locked"] = locked
        self.log(f"{key.capitalize()} door {'locked' if locked else 'unlocked'}")
        return {key: dict(d)}

    def get_sensors(self):
        return {
            "indoor_f": round(self.temp, 1),
            "outdoor_f": OUTDOOR_TEMP,
            "doors": {d: "open" if v["open"] else "closed" for d, v in self.doors.items()},
            "motion": {r: t is not None and self.clock - t < MOTION_SECONDS for r, t in self.motion.items()},
        }

    def get_events(self, limit=20):
        _number(limit, 1, 200, "limit")
        return {"events": list(self.events)[-int(limit):]}

    # ---------- what only people can do ----------
    def drop(self, what, cell):
        with self.lock:
            if cell in self.floor and cell not in (self.pos, DOCK):
                (self.dirt if what == "dirt" else self.socks).add(cell)

    def walk_in(self, cell):
        with self.lock:
            room = self.room_at(cell)
            if room in ROOMS:
                self.motion[room] = self.clock
                self.log(f"Motion in the {room}")

    def toggle_door(self, door):
        """Open or close an outside door by hand. A locked door won't open."""
        with self.lock:
            d = self.doors[door]
            if not d["open"] and d["locked"]:
                return False
            d["open"] = not d["open"]
            self.log(f"{door.capitalize()} door {'opened' if d['open'] else 'closed'}")
            return True

    def service_roomba(self):
        """Pick it up: clear a jam, empty the bin, carry it home if the battery died."""
        with self.lock:
            self.socks.discard(self.pos)
            was = self.state
            self.bin, self.error = 0.0, None
            if was == "dead":
                self._drop_job()
                self.pos, self.state = DOCK, "docked"
            elif was == "stuck":
                self.state = "cleaning" if self.todo else "idle"
            self.log("Roomba serviced by hand")
