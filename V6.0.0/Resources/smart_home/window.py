"""The house, drawn live. Click to mess with it."""
import time

from PyQt6.QtCore import QPointF, QRectF, Qt, QTimer
from PyQt6.QtGui import QColor, QFont, QPainter, QPen
from PyQt6.QtWidgets import (QApplication, QButtonGroup, QHBoxLayout, QLabel, QListWidget,
                             QMessageBox, QPushButton, QVBoxLayout, QWidget)

from .hub import Hub
from .sim import DOCK, EXTERIOR_DOORS, FURNITURE, H, ROOMS, W, Home

CELL = 28
TOOLS = [("Person", "person"), ("Dirt", "dirt"), ("Sock", "sock")]


class HouseView(QWidget):
    def __init__(self, home):
        super().__init__()
        self.home = home
        self.tool = "person"
        self.person = None
        self.setFixedSize(W * CELL, H * CELL)

    def mousePressEvent(self, event):
        cell = (int(event.position().x() // CELL), int(event.position().y() // CELL))
        for door, at in EXTERIOR_DOORS.items():
            if cell == at:
                self.home.toggle_door(door)
                return
        if cell == self.home.pos:
            self.home.service_roomba()
        elif self.tool == "person":
            if cell in self.home.floor:
                self.person = cell
                self.home.walk_in(cell)
        else:
            self.home.drop(self.tool, cell)

    def paintEvent(self, _event):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        with self.home.lock:
            self._paint(p, self.home)
        p.end()

    def _paint(self, p, home):
        def rect(r):
            return QRectF(r[0] * CELL, r[1] * CELL, (r[2] - r[0] + 1) * CELL, (r[3] - r[1] + 1) * CELL)

        def dot(cell, radius, color):
            p.setBrush(QColor(color))
            p.drawEllipse(QPointF((cell[0] + .5) * CELL, (cell[1] + .5) * CELL), radius, radius)

        p.fillRect(self.rect(), QColor("#2b2f3a"))
        p.setPen(Qt.PenStyle.NoPen)
        for x, y in home.floor:
            p.fillRect(QRectF(x * CELL, y * CELL, CELL, CELL), QColor("#7d7364"))
        for name, r in ROOMS.items():
            light = home.lights[name]
            glow = light["brightness"] / 100 if light["on"] else 0
            dark, lit = QColor("#5a5d6b"), QColor("#f3dfae")
            mix = [round(a + (b - a) * glow) for a, b in
                   zip(dark.getRgb()[:3], lit.getRgb()[:3])]
            p.fillRect(rect(r), QColor(*mix))
        for x, y in home.cleaned:
            p.fillRect(QRectF(x * CELL, y * CELL, CELL, CELL), QColor(90, 190, 220, 60))
        p.setFont(QFont("Sans Serif", 8))
        for name, r in FURNITURE.items():
            p.setPen(Qt.PenStyle.NoPen)
            p.setBrush(QColor("#8a5f3c"))
            p.drawRoundedRect(rect(r).adjusted(2, 2, -2, -2), 5, 5)
            p.setPen(QColor("white"))
            p.drawText(rect(r), Qt.AlignmentFlag.AlignCenter, name)
        p.setFont(QFont("Sans Serif", 10, QFont.Weight.Bold))
        for name, r in ROOMS.items():
            p.setPen(QColor("#222") if home.lights[name]["on"] else QColor("#ddd"))
            p.drawText(rect(r).adjusted(0, 0, -6, -4),
                       Qt.AlignmentFlag.AlignRight | Qt.AlignmentFlag.AlignBottom, name)
        p.setPen(Qt.PenStyle.NoPen)
        for c in home.dirt:
            dot(c, 4, "#5b3a1e")
        for x, y in home.socks:
            p.setBrush(QColor("#e8508a"))
            p.drawRoundedRect(QRectF(x * CELL + 9, y * CELL + 5, 8, 16), 3, 3)
            p.drawRoundedRect(QRectF(x * CELL + 9, y * CELL + 15, 15, 8), 3, 3)
        for door, (x, y) in EXTERIOR_DOORS.items():
            d = home.doors[door]
            color = "#e5533d" if d["open"] else "#3fae5a" if d["locked"] else "#e0b03a"
            p.fillRect(QRectF(x * CELL, y * CELL, CELL, CELL), QColor(color))
        p.fillRect(QRectF(DOCK[0] * CELL + 3, DOCK[1] * CELL + 3, CELL - 6, CELL - 6), QColor("#222"))
        if self.person:
            dot(self.person, 9, "#3b6fd8")
        p.setPen(QPen(QColor("white"), 2))
        dot(home.pos, 12, "#d33" if home.state in ("stuck", "dead") else "#333")
        p.setPen(Qt.PenStyle.NoPen)
        dot(home.pos, 4, "#ffb020" if home.error else "#4be07a")


class HouseWindow(QWidget):
    def __init__(self, home):
        super().__init__()
        self.home = home
        self.setWindowTitle("DLDSPT Smart Home (simulated)")
        self.view = HouseView(home)
        self.status = QLabel()
        self.log = QListWidget()
        self.log.setFixedHeight(110)
        self._shown = None

        bar = QHBoxLayout()
        bar.addWidget(QLabel("Click places:"))
        group = QButtonGroup(self)
        for label, tool in TOOLS:
            b = QPushButton(label)
            b.setCheckable(True)
            b.setChecked(tool == self.view.tool)
            b.clicked.connect(lambda _checked, t=tool: setattr(self.view, "tool", t))
            group.addButton(b)
            bar.addWidget(b)
        bar.addStretch()
        hint = QLabel("Click the roomba to free/empty it, or a coloured door to open/close it "
                      "(green locked, yellow unlocked, red open).")

        layout = QVBoxLayout(self)
        layout.addLayout(bar)
        layout.addWidget(hint)
        layout.addWidget(self.view)
        layout.addWidget(self.status)
        layout.addWidget(self.log)

        self._last = time.monotonic()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self._tick)
        self.timer.start(50)
        self.refresh()

    def _tick(self):
        now = time.monotonic()
        self.home.tick(min(now - self._last, 1.0))
        self._last = now
        self.refresh()

    def refresh(self):
        with self.home.lock:
            r = self.home.roomba_status()
            events = list(self.home.events)[-50:]
            climate = f"{self.home.temp:.1f}F (target {self.home.target:g}F, {self.home.mode})"
        self.status.setText(
            f"SIMULATED   |   Roomba: {r['state']}   battery {r['battery_percent']}%   "
            f"bin {r['bin_percent']}%   |   {climate}" + (f"   |   {r['error']}" if r["error"] else ""))
        if events != self._shown:
            self._shown = events
            self.log.clear()
            self.log.addItems([f"{e['time']}  {e['event']}" for e in events])
            self.log.scrollToBottom()
        self.view.update()


def main():
    app = QApplication.instance() or QApplication([])
    home = Home()
    try:
        hub = Hub(home)
    except OSError as e:
        QMessageBox.critical(None, "Smart Home", f"Couldn't start the hub. Is Smart Home already open?\n\n{e}")
        return
    hub.start()
    try:
        window = HouseWindow(home)
        window.show()
        print(f"Smart Home is running on 127.0.0.1:{hub.server_address[1]}. Close its window to stop.")
        app.exec()
    finally:
        hub.stop()
