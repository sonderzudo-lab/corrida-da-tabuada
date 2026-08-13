--!strict
-- GateService
--
-- Autoridade do servidor sobre as respostas. O cliente NUNCA envia "acertei":
-- ele só recebe o resultado já decidido aqui. Não existe RemoteEvent de
-- cliente -> servidor neste fluxo, de propósito.
--
-- Identificação das portas: por CollectionService tag + atributos, nunca por
-- nome de instância. Assim o TrackBuilder pode nomear as partes como quiser.
--
-- CONTRATO com o TrackBuilder — cada porta precisa ter:
--   tag        "TabuadaDoor"
--   atributo   SegmentIndex : number  (a qual segmento a porta pertence)
--   atributo   OptionIndex  : number  (posição da porta, 1..DOORS_PER_GATE)
-- E o TrackBuilder precisa expor:
--   .getSegmentStartCFrame(index: number) -> CFrame
--   .ensureAround(index: number)
-- Para saber quais números pintar nas portas, o TrackBuilder chama
--   QuestionBank.getQuestion(segmentIndex).options
-- Isso mora no Shared, NÃO aqui: se morasse aqui, TrackBuilder e GateService
-- se requereriam em ciclo e nenhum dos dois carregaria.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local QuestionBank = require(Shared:WaitForChild("QuestionBank"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AnswerResult = Remotes:WaitForChild("AnswerResult") :: RemoteEvent
local ProgressUpdated = Remotes:WaitForChild("ProgressUpdated") :: RemoteEvent
local QuestionChanged = Remotes:WaitForChild("QuestionChanged") :: RemoteEvent

local ProgressService = require(script.Parent:WaitForChild("ProgressService"))
local TrackBuilder = require(script.Parent:WaitForChild("TrackBuilder"))

local DOOR_TAG = "TabuadaDoor"
-- Touched dispara dezenas de vezes por travessia; sem isso a criança leva
-- 20 respostas erradas ao encostar uma vez na parede da porta.
local TOUCH_DEBOUNCE = 1.0

local GateService = {}

local lastTouchAt: { [Player]: number } = {}
-- Trava durante o teleporte: senão o próprio reposicionamento gera novos Touched.
local resolving: { [Player]: boolean } = {}

local function sendBackTo(player: Player, segmentIndex: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	root.CFrame = TrackBuilder.getSegmentStartCFrame(segmentIndex)
	root.AssemblyLinearVelocity = Vector3.zero
end

--[[
	Recuo por erro: puxa o jogador SETBACK_DISTANCE studs pra trás a partir da
	porta, sem nunca passar do início do segmento.

	Voltar o segmento inteiro (120 studs) castiga demais, e castiga mais
	exatamente quem está com mais dificuldade — a criança que erra é a que
	corre mais. O recuo curto mantém o custo do erro sem transformar a conta
	errada em dois minutos de caminhada.

	Projetado sobre o LookVector do segmento em vez de mexer no Z direto, pra
	não quebrar caso a pista mude de eixo.
]]
local function setBackFrom(player: Player, door: BasePart, segmentIndex: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local startCFrame = TrackBuilder.getSegmentStartCFrame(segmentIndex)
	local look = startCFrame.LookVector
	local travelled = (door.Position - startCFrame.Position):Dot(look)
	local target = math.clamp(travelled - Config.SETBACK_DISTANCE, 0, travelled)

	root.CFrame = startCFrame.Rotation + (startCFrame.Position + look * target)
	root.AssemblyLinearVelocity = Vector3.zero
end

--[[
	Coração da validação. Chamado só pelo Touched das portas.
	`door` é a parte tocada; toda a decisão sai de atributos do servidor e do
	estado em ProgressService — nada do que o cliente diz entra aqui.
]]
function GateService.onDoorTouched(player: Player, door: BasePart)
	if resolving[player] then
		return
	end

	local now = os.clock()
	if now - (lastTouchAt[player] or 0) < TOUCH_DEBOUNCE then
		return
	end

	local segmentIndex = door:GetAttribute("SegmentIndex") :: number?
	local optionIndex = door:GetAttribute("OptionIndex") :: number?
	if typeof(segmentIndex) ~= "number" or typeof(optionIndex) ~= "number" then
		warn(`[GateService] porta sem atributos: {door:GetFullName()}`)
		return
	end

	local state = ProgressService.getState(player)
	if not state then
		return
	end

	-- Voltando pra trás em segmento já vencido: só passa, não é resposta.
	if segmentIndex < state.segmento then
		return
	end

	-- Chegou num portão adiante do seu sem ter passado pelo atual. Ou o mapa
	-- deixou um buraco, ou é exploit. Nos dois casos, devolve pro lugar certo.
	if segmentIndex > state.segmento then
		resolving[player] = true
		sendBackTo(player, state.segmento)
		task.wait(0.2)
		resolving[player] = false
		return
	end

	lastTouchAt[player] = now
	resolving[player] = true

	local question = QuestionBank.getQuestion(segmentIndex)
	local correct = optionIndex == question.correctIndex
	local chosen = question.options[optionIndex]

	ProgressService.registerAnswer(player, correct)

	AnswerResult:FireClient(player, {
		correct = correct,
		chosen = chosen,
		answer = question.answer,
		a = question.a,
		b = question.b,
	})

	-- Relê o estado em vez de reusar `state`: não dá pra assumir que o
	-- ProgressService mutou a mesma tabela em vez de devolver uma cópia.
	local updated = ProgressService.getState(player)

	if correct then
		TrackBuilder.ensureAround(updated.segmento)
		local nextQuestion = QuestionBank.getQuestion(updated.segmento)
		QuestionChanged:FireClient(player, {
			segmento = updated.segmento,
			a = nextQuestion.a,
			b = nextQuestion.b,
		})
	else
		-- Errou: recua um pouco e reencontra a MESMA conta. Sem perder pontos,
		-- sem tela de derrota. O cliente mostra "7 × 8 = 56" durante a volta,
		-- que é o que transforma a repetição em aprendizado em vez de chute.
		setBackFrom(player, door, segmentIndex)
	end

	ProgressUpdated:FireClient(player, updated)

	task.wait(0.3)
	resolving[player] = false
end

--[[
	Só o servidor escuta Touched. Vale para portas que já existem e para as que
	o streaming criar depois.
]]
local function bindDoor(door: Instance)
	if not door:IsA("BasePart") then
		return
	end

	door.Touched:Connect(function(hit: BasePart)
		local character = hit:FindFirstAncestorOfClass("Model")
		if not character then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end
		GateService.onDoorTouched(player, door)
	end)
end

function GateService.init()
	for _, door in CollectionService:GetTagged(DOOR_TAG) do
		bindDoor(door)
	end
	CollectionService:GetInstanceAddedSignal(DOOR_TAG):Connect(bindDoor)

	Players.PlayerRemoving:Connect(function(player)
		lastTouchAt[player] = nil
		resolving[player] = nil
	end)
end

return GateService
