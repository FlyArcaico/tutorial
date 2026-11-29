-- GENERADO por el script de Blender de GoblinWarrior: no editar a mano (se sobrescribe).
-- Medidas en coordenadas de Blender (1 unidad = 1 stud; mira hacia -Y, arriba es +Z).
-- server/MeshRig.luau las usa para montar el modelo importado en Roblox.
return {
	Template = "GoblinWarrior",
	Root = Vector3.new(0.0000, 0.0309, 2.6603),
	Parts = {
		LowerTorso = {
			Center = Vector3.new(0.0120, -0.0066, 2.4821),
			Size = Vector3.new(1.4056, 1.2428, 1.4967),
			Triangles = 5132,
		},
		UpperTorso = {
			Center = Vector3.new(-0.0000, -0.1513, 3.6449),
			Size = Vector3.new(1.7826, 1.3356, 1.8365),
			Triangles = 16401,
		},
		Head = {
			Center = Vector3.new(-0.0000, -0.2850, 4.8485),
			Size = Vector3.new(3.0394, 1.6541, 1.3064),
			Triangles = 13573,
		},
		LeftUpperArm = {
			Center = Vector3.new(0.7913, -0.1608, 3.7788),
			Size = Vector3.new(0.8777, 0.8774, 1.3705),
			Triangles = 4676,
		},
		LeftLowerArm = {
			Center = Vector3.new(0.9688, -0.1933, 2.8885),
			Size = Vector3.new(0.4904, 0.5220, 1.0526),
			Triangles = 1560,
		},
		LeftHand = {
			Center = Vector3.new(0.9995, -0.3263, 2.3558),
			Size = Vector3.new(0.3300, 0.3513, 0.6405),
			Triangles = 1560,
		},
		RightUpperArm = {
			Center = Vector3.new(-0.7913, -0.1674, 3.7811),
			Size = Vector3.new(0.8777, 0.8833, 1.3751),
			Triangles = 4676,
		},
		RightLowerArm = {
			Center = Vector3.new(-0.9643, -0.2000, 2.8864),
			Size = Vector3.new(0.4941, 0.5184, 1.0566),
			Triangles = 1560,
		},
		RightHand = {
			Center = Vector3.new(-1.0183, -0.3313, 2.3499),
			Size = Vector3.new(0.2998, 0.3588, 0.6562),
			Triangles = 1560,
		},
		LeftUpperLeg = {
			Center = Vector3.new(0.2975, -0.0378, 2.1012),
			Size = Vector3.new(0.7210, 0.6231, 1.6266),
			Triangles = 1000,
		},
		LeftLowerLeg = {
			Center = Vector3.new(0.4574, -0.0784, 0.9696),
			Size = Vector3.new(0.6199, 0.6921, 1.4332),
			Triangles = 2224,
		},
		LeftFoot = {
			Center = Vector3.new(0.4641, -0.1214, 0.3448),
			Size = Vector3.new(0.4296, 0.7246, 0.6842),
			Triangles = 912,
		},
		RightUpperLeg = {
			Center = Vector3.new(-0.2978, -0.0377, 2.1012),
			Size = Vector3.new(0.7216, 0.6233, 1.6266),
			Triangles = 1000,
		},
		RightLowerLeg = {
			Center = Vector3.new(-0.4584, -0.0765, 0.9696),
			Size = Vector3.new(0.6219, 0.6976, 1.4332),
			Triangles = 2224,
		},
		RightFoot = {
			Center = Vector3.new(-0.4641, -0.1214, 0.3447),
			Size = Vector3.new(0.4296, 0.7246, 0.6840),
			Triangles = 912,
		},
		Sword = {
			Center = Vector3.new(-1.0322, -0.9595, 1.6388),
			Size = Vector3.new(0.5859, 1.9171, 1.7304),
			Triangles = 1492,
			Attach = "RightHand",
			Hidden = false,
		},
		Shield = {
			Center = Vector3.new(1.2459, -0.4624, 2.1796),
			Size = Vector3.new(0.8117, 1.4901, 1.5964),
			Triangles = 2812,
			Attach = "LeftHand",
			Hidden = false,
		},
	},
	Joints = {
		{
			Name = "Root",
			Part0 = "HumanoidRootPart",
			Part1 = "LowerTorso",
			Position = Vector3.new(0.0000, 0.0309, 2.6603),
		},
		{ Name = "Waist", Part0 = "LowerTorso", Part1 = "UpperTorso", Position = Vector3.new(0.0000, 0.0000, 2.9696) },
		{ Name = "Neck", Part0 = "UpperTorso", Part1 = "Head", Position = Vector3.new(0.0000, -0.3093, 4.5627) },
		{
			Name = "LeftShoulder",
			Part0 = "UpperTorso",
			Part1 = "LeftUpperArm",
			Position = Vector3.new(0.6805, -0.1547, 4.0214),
		},
		{
			Name = "LeftElbow",
			Part0 = "LeftUpperArm",
			Part1 = "LeftLowerArm",
			Position = Vector3.new(0.9125, -0.1083, 3.2480),
		},
		{
			Name = "LeftWrist",
			Part0 = "LeftLowerArm",
			Part1 = "LeftHand",
			Position = Vector3.new(1.0053, -0.2939, 2.5211),
		},
		{
			Name = "LeftHip",
			Part0 = "LowerTorso",
			Part1 = "LeftUpperLeg",
			Position = Vector3.new(0.2939, 0.0309, 2.4747),
		},
		{
			Name = "LeftKnee",
			Part0 = "LeftUpperLeg",
			Part1 = "LeftLowerLeg",
			Position = Vector3.new(0.4485, -0.1547, 1.4848),
		},
		{
			Name = "LeftAnkle",
			Part0 = "LeftLowerLeg",
			Part1 = "LeftFoot",
			Position = Vector3.new(0.4640, 0.0464, 0.4640),
		},
		{
			Name = "RightShoulder",
			Part0 = "UpperTorso",
			Part1 = "RightUpperArm",
			Position = Vector3.new(-0.6805, -0.1547, 4.0214),
		},
		{
			Name = "RightElbow",
			Part0 = "RightUpperArm",
			Part1 = "RightLowerArm",
			Position = Vector3.new(-0.9125, -0.1083, 3.2480),
		},
		{
			Name = "RightWrist",
			Part0 = "RightLowerArm",
			Part1 = "RightHand",
			Position = Vector3.new(-1.0053, -0.2939, 2.5211),
		},
		{
			Name = "RightHip",
			Part0 = "LowerTorso",
			Part1 = "RightUpperLeg",
			Position = Vector3.new(-0.2939, 0.0309, 2.4747),
		},
		{
			Name = "RightKnee",
			Part0 = "RightUpperLeg",
			Part1 = "RightLowerLeg",
			Position = Vector3.new(-0.4485, -0.1547, 1.4848),
		},
		{
			Name = "RightAnkle",
			Part0 = "RightLowerLeg",
			Part1 = "RightFoot",
			Position = Vector3.new(-0.4640, 0.0464, 0.4640),
		},
	},
}
