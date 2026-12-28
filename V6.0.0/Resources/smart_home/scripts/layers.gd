@tool
extends RefCounted
## Names for the physics and render layers in project.godot.

const STRUCTURE := 1
const FURNITURE := 2
const DOORS := 4
const LIVING := 8
const ROOMBAS := 16
const LOOSE := 32
const TOUCHABLE := 64

const SEE_HOUSE := 1
const SEE_CEILINGS := 2
const SEE_YOUR_BODY := 4
const SEE_SMOKE := 8
const SEE_INFRARED := 1 << 19
