--!strict
-- FeedbackController
--
-- O momento da resposta, do ponto de vista da criança.
--
-- A peça que importa aqui não é o efeito bonito do acerto: é o erro. Com 3
-- portas, errar duas vezes garante o acerto por eliminação — dá pra vencer o
-- jogo inteiro sem fazer uma conta. O que impede isso é mostrar a conta
-- resolvida ("7 × 8 = 56") no instante do erro, bem grande, antes da criança
-- voltar. Aí a segunda tentativa é repetição do que ela acabou de ler, não
-- chute entre as duas portas que sobraram.
--
-- Por isso o erro fica MAIS tempo na tela que o acerto, e não o contrário.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AnswerResult = Remotes:WaitForChild("AnswerResult") :: RemoteEvent

local player = Players.LocalPlayer

local FeedbackController = {}

-- Pegue dois sons curtos no Toolbox e cole os IDs aqui. Deixados vazios de
-- propósito: id de áudio inventado ou toca a coisa errada, ou não toca nada.
local CORRECT_SOUND_ID = ""
local WRONG_SOUND_ID = ""

local CORRECT_HOLD = 0.9
-- Tempo suficiente pra ler a conta resolvida, curto o bastante pra não virar
-- punição. Se as crianças reclamarem de lentidão, mexa aqui antes de qualquer
-- outra coisa.
local WRONG_HOLD = 2.2

local FADE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local COLOR_CORRECT = Color3.fromRGB(76, 175, 80)
local COLOR_WRONG = Color3.fromRGB(229, 115, 60)

local gui: ScreenGui
local panel: Frame
local mainLabel: TextLabel
local subLabel: TextLabel
local correctSound: Sound
local wrongSound: Sound

-- Sequência de exibições, pra uma resposta rápida não apagar o aviso da outra
-- pela metade.
local showToken = 0

local function buildGui()
	local playerGui = player:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "TabuadaFeedback"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.Parent = playerGui

	panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(1, 0.34)
	panel.Position = UDim2.fromScale(0, 0.30)
	panel.BackgroundTransparency = 1
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui

	mainLabel = Instance.new("TextLabel")
	mainLabel.Size = UDim2.fromScale(1, 0.68)
	mainLabel.BackgroundTransparency = 1
	mainLabel.Font = Enum.Font.FredokaOne
	mainLabel.TextScaled = true
	mainLabel.TextColor3 = Color3.new(1, 1, 1)
	mainLabel.Text = ""
	mainLabel.Parent = panel

	-- Contorno grosso: o texto aparece sobre o mapa, que muda de cor a cada
	-- tabuada. Sem isso ele some no chão claro.
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 6
	stroke.Color = Color3.fromRGB(20, 20, 20)
	stroke.Parent = mainLabel

	subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.fromScale(1, 0.22)
	subLabel.Position = UDim2.fromScale(0, 0.70)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextScaled = true
	subLabel.TextColor3 = Color3.new(1, 1, 1)
	subLabel.Text = ""
	subLabel.Parent = panel

	local subStroke = Instance.new("UIStroke")
	subStroke.Thickness = 4
	subStroke.Color = Color3.fromRGB(20, 20, 20)
	subStroke.Parent = subLabel
end

local function buildSounds()
	correctSound = Instance.new("Sound")
	correctSound.Name = "Correct"
	correctSound.SoundId = CORRECT_SOUND_ID
	correctSound.Volume = 0.5
	correctSound.Parent = gui

	wrongSound = Instance.new("Sound")
	wrongSound.Name = "Wrong"
	wrongSound.SoundId = WRONG_SOUND_ID
	wrongSound.Volume = 0.4
	wrongSound.Parent = gui
end

local function show(main: string, sub: string, color: Color3, hold: number, sound: Sound)
	showToken += 1
	local token = showToken

	mainLabel.Text = main
	mainLabel.TextColor3 = color
	mainLabel.TextTransparency = 0
	subLabel.Text = sub
	subLabel.TextTransparency = 0
	panel.Visible = true

	if sound.SoundId ~= "" then
		sound:Play()
	end

	task.delay(hold, function()
		if token ~= showToken then
			return
		end
		TweenService:Create(mainLabel, FADE, { TextTransparency = 1 }):Play()
		TweenService:Create(subLabel, FADE, { TextTransparency = 1 }):Play()
		task.delay(FADE.Time, function()
			if token == showToken then
				panel.Visible = false
			end
		end)
	end)
end

type Result = {
	correct: boolean,
	chosen: number?,
	answer: number,
	a: number,
	b: number,
}

local function onAnswer(result: Result)
	if result.correct then
		-- No acerto o texto é a própria conta, não um "Boa!". A criança acabou
		-- de resolver — ver o resultado escrito fecha o ciclo e ajuda a fixar.
		show(
			`{result.a} × {result.b} = {result.answer}`,
			"Isso! 🎉",
			COLOR_CORRECT,
			CORRECT_HOLD,
			correctSound
		)
	else
		-- Palavra + cor, nunca só cor: cerca de 1 em cada 12 meninos não
		-- distingue vermelho de verde.
		show(
			`{result.a} × {result.b} = {result.answer}`,
			"Quase! A resposta é essa 👆",
			COLOR_WRONG,
			WRONG_HOLD,
			wrongSound
		)
	end
end

function FeedbackController.init()
	buildGui()
	buildSounds()
	AnswerResult.OnClientEvent:Connect(onAnswer)
end

return FeedbackController
