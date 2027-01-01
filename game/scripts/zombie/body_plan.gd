class_name BodyPlan
## The shared description of a humanoid: hit shapes, how hard each part is to
## cut or tear, and the joints the simulation moves. Bone names are Godot's
## humanoid names, so any model that uses them fits.

## bone: [end bone, radius, can come off, cut toughness, pull metres]
## Cut toughness is how many full cross-sections of blade travel it takes.
const PARTS: Dictionary[StringName, Array] = {
	&"Hips": [&"Spine", 0.145, false, 0.0, 0.0],
	&"Spine": [&"Chest", 0.135, false, 0.0, 0.0],
	&"Chest": [&"UpperChest", 0.15, false, 0.0, 0.0],
	&"UpperChest": [&"Neck", 0.145, false, 0.0, 0.0],
	&"Head": [&"HeadTop", 0.1, true, 1.0, 0.50],
	&"LeftUpperArm": [&"LeftLowerArm", 0.055, true, 1.1, 0.45],
	&"LeftLowerArm": [&"LeftHand", 0.045, true, 0.8, 0.35],
	&"LeftHand": [&"LeftHandEnd", 0.045, true, 0.6, 0.30],
	&"RightUpperArm": [&"RightLowerArm", 0.055, true, 1.1, 0.45],
	&"RightLowerArm": [&"RightHand", 0.045, true, 0.8, 0.35],
	&"RightHand": [&"RightHandEnd", 0.045, true, 0.6, 0.30],
	&"LeftUpperLeg": [&"LeftLowerLeg", 0.082, true, 1.5, 0.60],
	&"LeftLowerLeg": [&"LeftFoot", 0.058, true, 1.7, 0.45],
	&"LeftFoot": [&"LeftToes", 0.045, true, 0.7, 0.35],
	&"RightUpperLeg": [&"RightLowerLeg", 0.082, true, 1.5, 0.60],
	&"RightLowerLeg": [&"RightFoot", 0.058, true, 1.7, 0.45],
	&"RightFoot": [&"RightToes", 0.045, true, 0.7, 0.35],
}

## Nearest simulated ancestor of each simulated joint.
const PARENT: Dictionary[StringName, StringName] = {
	&"Spine": &"Hips", &"Chest": &"Spine", &"UpperChest": &"Chest",
	&"Neck": &"UpperChest", &"Head": &"Neck", &"HeadTop": &"Head",
	&"LeftUpperArm": &"UpperChest", &"LeftLowerArm": &"LeftUpperArm",
	&"LeftHand": &"LeftLowerArm", &"LeftHandEnd": &"LeftHand",
	&"RightUpperArm": &"UpperChest", &"RightLowerArm": &"RightUpperArm",
	&"RightHand": &"RightLowerArm", &"RightHandEnd": &"RightHand",
	&"LeftUpperLeg": &"Hips", &"LeftLowerLeg": &"LeftUpperLeg",
	&"LeftFoot": &"LeftLowerLeg", &"LeftToes": &"LeftFoot",
	&"RightUpperLeg": &"Hips", &"RightLowerLeg": &"RightUpperLeg",
	&"RightFoot": &"RightLowerLeg", &"RightToes": &"RightFoot",
}

## Rest positions of the stand-in, metres, facing +Z. A real model supplies its own.
const STANDIN_REST: Dictionary[StringName, Vector3] = {
	&"Hips": Vector3(0, 0.96, 0), &"Spine": Vector3(0, 1.08, 0),
	&"Chest": Vector3(0, 1.20, 0), &"UpperChest": Vector3(0, 1.33, 0),
	&"Neck": Vector3(0, 1.50, -0.01), &"Head": Vector3(0, 1.57, 0.0),
	&"HeadTop": Vector3(0, 1.79, 0.01), &"Jaw": Vector3(0, 1.61, 0.02),
	&"LeftUpperArm": Vector3(0.19, 1.44, -0.01), &"LeftLowerArm": Vector3(0.47, 1.44, -0.01),
	&"LeftHand": Vector3(0.72, 1.44, -0.01), &"LeftHandEnd": Vector3(0.81, 1.44, -0.01),
	&"RightUpperArm": Vector3(-0.19, 1.44, -0.01), &"RightLowerArm": Vector3(-0.47, 1.44, -0.01),
	&"RightHand": Vector3(-0.72, 1.44, -0.01), &"RightHandEnd": Vector3(-0.81, 1.44, -0.01),
	&"LeftUpperLeg": Vector3(0.10, 0.92, 0), &"LeftLowerLeg": Vector3(0.10, 0.50, 0.01),
	&"LeftFoot": Vector3(0.10, 0.09, -0.02), &"LeftToes": Vector3(0.10, 0.03, 0.13),
	&"RightUpperLeg": Vector3(-0.10, 0.92, 0), &"RightLowerLeg": Vector3(-0.10, 0.50, 0.01),
	&"RightFoot": Vector3(-0.10, 0.09, -0.02), &"RightToes": Vector3(-0.10, 0.03, 0.13),
}

const BRAIN_RADIUS := 0.072


static func is_under(joint: StringName, root: StringName) -> bool:
	while joint != &"":
		if joint == root:
			return true
		joint = PARENT.get(joint, &"")
	return false
