class_name Wounds
extends RefCounted
## What has been done to one body, and nothing about how it looks or moves.
## Rules: only brain damage or losing the head kills; a blade is never refused;
## the back of the knee disables its leg.

const TENDON_AREA := 0.0012
const BRAIN_AREA := 0.002

var cut: Dictionary[StringName, float] = {}
var tear: Dictionary[StringName, float] = {}
var gone: Dictionary[StringName, bool] = {}
var tendon: Dictionary[StringName, float] = {&"LeftLowerLeg": 0.0, &"RightLowerLeg": 0.0}
## A living person, who also dies without a heart or both lungs, or by bleeding out.
var mortal := false
var blood := 1.0
var skull := 0.0
var brain := 0.0


func is_gone(part: StringName) -> bool:
	while part != &"":
		if gone.has(part):
			return true
		part = BodyPlan.PARENT.get(part, &"")
	return false


func dead() -> bool:
	return brain >= 1.0 or is_gone(&"Head") or (mortal and blood <= 0.0)


func leg_works(side: String) -> bool:
	return not is_gone(StringName(side + "LowerLeg")) \
		and not is_gone(StringName(side + "Foot")) \
		and tendon[StringName(side + "LowerLeg")] < 1.0


func arm_works(side: String) -> bool:
	return not is_gone(StringName(side + "Hand"))


## Blade travel through a joint. Returns true when the part comes off.
func slice(joint: StringName, area: float) -> bool:
	var p := BodyPlan.PARTS[joint]
	if not p[2] or is_gone(joint):
		return false
	cut[joint] = cut.get(joint, 0.0) + area / (PI * p[1] * p[1])
	return cut[joint] >= p[3]


## Returns true on the slice that disables the leg.
func slice_knee(joint: StringName, area: float) -> bool:
	var before := tendon[joint]
	tendon[joint] = before + area / TENDON_AREA
	return before < 1.0 and tendon[joint] >= 1.0


func slice_brain(area: float) -> void:
	brain += area / BRAIN_AREA


func stab_brain() -> void:
	brain = 1.0


## Blunt hit to the head. Returns true when the skull gives way.
func bludgeon(speed: float, heaviness: float) -> bool:
	if skull >= 1.0:
		return false
	skull += clampf((speed - 1.5) * 0.1, 0.03, 0.4) * heaviness
	if skull >= 1.0:
		brain = 1.0
		return true
	return false


## How far hands must pull to take the part off, in metres. Deep cuts halve it.
func pull_needed(part: StringName) -> float:
	var p := BodyPlan.PARTS[part]
	return p[4] * (1.0 - 0.5 * clampf(cut.get(part, 0.0) / (p[3] * 0.5), 0.0, 1.0))


## Two hands do the full work. One hand only manages once the joint is cut deep.
func pull(part: StringName, metres: float, hands: int) -> bool:
	var p := BodyPlan.PARTS[part]
	if not p[2] or is_gone(part):
		return false
	var deep: bool = cut.get(part, 0.0) >= p[3] * 0.5
	var power := 1.0 if hands >= 2 or deep else 0.3
	tear[part] = maxf(tear.get(part, 0.0), metres * power / pull_needed(part))
	return tear[part] >= 1.0


func sever(part: StringName) -> void:
	gone[part] = true
