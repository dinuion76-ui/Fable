-- The R6 fighting poses, shared by the fighters in the game (ApacheClient) and the journal's weapon scenes (ApacheWeapons).
-- R6 has a single joint per shoulder (no elbow / wrist), so these poses describe the WHOLE arm's rotation in torso
-- space: { pitch (+ raises the arm forward), yaw (+ swings it toward the character's left), abduct (+ toward the
-- right), twist (about the arm's own axis) }. They are converted to Motor6D.Transform through each joint's C0/C1, so
-- both arms read the same way. Torso = body twist (+ turns the chest left, bringing the right shoulder forward),
-- Lean = forward lean; the head counter-rotates so the view stays on target.
-- Hold = standing with each weapon; Actions = the swing keyframes { seconds, what changes from the hold pose }.
local rad = math.rad
local Poses = {}
Poses.Hold = {
	-- two-handed: both arms angle in so the support hand meets the gun hand (R6 has no elbows), chest turned to keep
	-- the pair centred; the grip yaw (GUN_GRIP_YAW) straightens the barrel back onto the aim line
	Gun = { RA = { 90, 30, 0, 0 }, LA = { 88, -58, 0, 0 }, Torso = -20, Lean = 2 },
	Knife = { RA = { 82, -2, 4, 0 }, LA = { 40, -22, 0, 0 }, Torso = 14, Lean = 4 }, -- blade held level
	Knuckles = { RA = { 76, 16, 0, 0 }, LA = { 82, -14, 0, 0 }, Torso = 10, Lean = 7 },
	Holster = { RA = { -24, 0, 12, 0 }, LA = { 6, 0, 0, 0 }, Torso = -12, Lean = 4 }, -- hand back and out at the thigh holster
	Block = { RA = { 122, 30, 0, 0 }, LA = { 118, -30, 0, 0 }, Torso = 4, Lean = 8 }, -- knuckles guard: both fists up in front of the face
}
Poses.Actions = {
	Gun = {
		{ 0.05, { RA = { 106, 30, 0, 0 }, LA = { 104, -58, 0, 0 }, Torso = -23 } }, -- recoil kick (both hands)
		{ 0.14, {} },
	},
	Knife = {
		[1] = { -- forehand slash right -> left
			{ 0.07, { RA = { 84, -58, 0, -20 }, Torso = -22, Lean = 2 } },
			{ 0.09, { RA = { 86, 58, 0, 25 }, Torso = 30, Lean = 9 } },
			{ 0.14, {} },
		},
		[2] = { -- backhand slash left -> right
			{ 0.07, { RA = { 86, 58, 0, 20 }, Torso = 26, Lean = 2 } },
			{ 0.09, { RA = { 82, -56, 0, -25 }, Torso = -24, Lean = 9 } },
			{ 0.14, {} },
		},
		[3] = { -- thrust
			{ 0.08, { RA = { 42, 0, 6, 0 }, Torso = -12, Lean = -2 } },
			{ 0.08, { RA = { 98, 4, 0, 0 }, Torso = 26, Lean = 14 } },
			{ 0.16, {} },
		},
	},
	Knuckles = {
		[1] = { -- right straight
			{ 0.05, { RA = { 60, 22, 0, 0 }, Torso = -10 } },
			{ 0.07, { RA = { 98, 4, 0, 0 }, Torso = 34, Lean = 18 } }, -- full extension, shoulder driven through
			{ 0.12, {} },
		},
		[2] = { -- left hook
			{ 0.05, { LA = { 82, 42, 0, 0 }, Torso = 20 } },
			{ 0.08, { LA = { 94, -38, 0, 0 }, Torso = -34, Lean = 16 } },
			{ 0.12, {} },
		},
		[3] = { -- right uppercut finisher
			{ 0.09, { RA = { 22, 10, 0, 0 }, Torso = -16, Lean = 12 } },
			{ 0.09, { RA = { 158, 6, 0, 0 }, Torso = 22, Lean = -6 } },
			{ 0.2, {} },
		},
	},
}
-- reload (1.6 s): tip the revolver up, off hand to the cylinder, thumb three rounds in, snap it shut back on the aim line
Poses.Reload = {
	{ 0.16, { RA = { 114, 8, 0, -35 }, LA = { 72, -24, 0, 0 }, Torso = -8, Lean = 0 } },
	{ 0.18, { RA = { 104, 16, 0, -62 }, LA = { 98, -44, 0, 0 }, Torso = -14, Lean = 4 } },
	{ 0.24, { RA = { 104, 16, 0, -62 }, LA = { 105, -51, 0, 26 }, Torso = -14, Lean = 5 } },
	{ 0.24, { RA = { 103, 17, 0, -60 }, LA = { 96, -42, 0, -14 }, Torso = -13, Lean = 4 } },
	{ 0.24, { RA = { 104, 16, 0, -62 }, LA = { 105, -51, 0, 26 }, Torso = -14, Lean = 5 } },
	{ 0.16, { RA = { 100, 26, 0, -8 }, LA = { 84, -64, 0, 0 }, Torso = -22, Lean = 2 } },
	{ 0.24, {} },
}
function Poses.arm(a): CFrame -- torso-space rotation of a hanging arm
	if not a then return CFrame.identity end
	return CFrame.Angles(0, rad(a[2] or 0), 0) * CFrame.Angles(rad(a[1] or 0), 0, 0) * CFrame.Angles(0, 0, rad(a[3] or 0))
		* CFrame.Angles(0, rad(a[4] or 0), 0)
end
return Poses
