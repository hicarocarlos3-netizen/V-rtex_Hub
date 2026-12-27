-- ============================================================
-- Vórtex-Hub | Themes (ModuleScript)
-- Local: ReplicatedStorage/VortexHub/Themes
-- Três temas com todos os tokens de cor usados pela interface.
-- ============================================================

local Themes = {}

Themes.Order = { "VortexDark", "OceanBlue", "CrimsonNight" }

Themes.Labels = {
	VortexDark = "Vórtex Escuro",
	OceanBlue = "Azul Oceano",
	CrimsonNight = "Noite Carmesim",
}

Themes.List = {
	VortexDark = {
		Background = Color3.fromRGB(18, 18, 24),
		Sidebar = Color3.fromRGB(24, 24, 32),
		TopBar = Color3.fromRGB(28, 26, 40),
		Card = Color3.fromRGB(32, 32, 44),
		CardHover = Color3.fromRGB(42, 40, 58),
		Accent = Color3.fromRGB(138, 92, 246),
		AccentText = Color3.fromRGB(255, 255, 255),
		Text = Color3.fromRGB(240, 240, 245),
		SubText = Color3.fromRGB(160, 160, 180),
		Stroke = Color3.fromRGB(60, 56, 84),
		ToggleOn = Color3.fromRGB(52, 199, 123),
		ToggleOff = Color3.fromRGB(80, 80, 96),
		Danger = Color3.fromRGB(235, 87, 87),
		Success = Color3.fromRGB(52, 199, 123),
		Warning = Color3.fromRGB(242, 184, 75),
		Input = Color3.fromRGB(26, 26, 36),
		Dropdown = Color3.fromRGB(36, 34, 50),
	},
	OceanBlue = {
		Background = Color3.fromRGB(10, 22, 38),
		Sidebar = Color3.fromRGB(13, 30, 50),
		TopBar = Color3.fromRGB(16, 38, 64),
		Card = Color3.fromRGB(18, 42, 68),
		CardHover = Color3.fromRGB(24, 56, 88),
		Accent = Color3.fromRGB(0, 170, 230),
		AccentText = Color3.fromRGB(255, 255, 255),
		Text = Color3.fromRGB(232, 244, 255),
		SubText = Color3.fromRGB(150, 180, 205),
		Stroke = Color3.fromRGB(34, 72, 108),
		ToggleOn = Color3.fromRGB(0, 200, 180),
		ToggleOff = Color3.fromRGB(50, 74, 98),
		Danger = Color3.fromRGB(240, 100, 100),
		Success = Color3.fromRGB(0, 200, 180),
		Warning = Color3.fromRGB(250, 200, 90),
		Input = Color3.fromRGB(12, 28, 46),
		Dropdown = Color3.fromRGB(20, 48, 76),
	},
	CrimsonNight = {
		Background = Color3.fromRGB(22, 12, 16),
		Sidebar = Color3.fromRGB(30, 15, 20),
		TopBar = Color3.fromRGB(40, 18, 26),
		Card = Color3.fromRGB(42, 20, 28),
		CardHover = Color3.fromRGB(58, 26, 36),
		Accent = Color3.fromRGB(220, 50, 80),
		AccentText = Color3.fromRGB(255, 255, 255),
		Text = Color3.fromRGB(250, 236, 238),
		SubText = Color3.fromRGB(190, 150, 158),
		Stroke = Color3.fromRGB(86, 36, 48),
		ToggleOn = Color3.fromRGB(230, 80, 100),
		ToggleOff = Color3.fromRGB(90, 60, 68),
		Danger = Color3.fromRGB(255, 110, 90),
		Success = Color3.fromRGB(90, 200, 140),
		Warning = Color3.fromRGB(245, 190, 80),
		Input = Color3.fromRGB(28, 14, 20),
		Dropdown = Color3.fromRGB(48, 22, 32),
	},
}

function Themes.Get(name: string?)
	if name and Themes.List[name] then
		return Themes.List[name], name
	end
	return Themes.List.VortexDark, "VortexDark"
end

return Themes
