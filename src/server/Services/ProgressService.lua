--!strict
-- ProgressService
--
-- Estado de cada jogador em memória. Fonte da verdade sobre em qual segmento
-- a criança está — o GateService consulta isso pra decidir se um portão é o
-- dela, e é isso que impede pular segmento.
--
-- Persistência NÃO é problema daqui: o DataService carrega e chama
-- .restore(), e lê de volta com .getState() na hora de salvar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local QuestionBank = require(Shared:WaitForChild("QuestionBank"))

local TrackBuilder = require(script.Parent:WaitForChild("TrackBuilder"))

local ProgressService = {}

export type State = {
	segmento: number,
	tabuadaAtual: number,
	acertos: number,
	erros: number,
	streak: number,
	melhorStreak: number,
}

local states: { [Player]: State } = {}

local function defaultState(): State
	return {
		segmento = 1,
		tabuadaAtual = QuestionBank.tableForSegment(1),
		acertos = 0,
		erros = 0,
		streak = 0,
		melhorStreak = 0,
	}
end

--[[
	Devolve a tabela viva do jogador (não uma cópia). Pode ser nil entre o
	PlayerAdded e o fim do carregamento — quem chama precisa tratar.
]]
function ProgressService.getState(player: Player): State?
	return states[player]
end

--[[
	Coloca o personagem no início do segmento em que ele parou. Sem isso o
	save não serve pra nada: a criança volta amanhã e recomeça do zero.
]]
local function placeCharacter(player: Player, character: Model)
	local state = states[player]
	if not state then
		return
	end

	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end

	TrackBuilder.ensureAround(state.segmento)
	root.CFrame = TrackBuilder.getSegmentStartCFrame(state.segmento)
end

--[[
	Aplica um estado vindo do DataStore. Campo a campo, e não trocando a tabela
	inteira, porque um save antigo pode não ter todos os campos de hoje — assim
	o que faltar continua com o padrão em vez de virar nil.
]]
function ProgressService.restore(player: Player, saved: { [string]: any }?)
	local state = states[player] or defaultState()
	if saved then
		for key, value in state :: any do
			if typeof(saved[key]) == typeof(value) then
				(state :: any)[key] = saved[key]
			end
		end
	end
	state.segmento = math.max(math.floor(state.segmento), 1)
	state.tabuadaAtual = QuestionBank.tableForSegment(state.segmento)
	states[player] = state

	-- O personagem nasce muito antes do GetAsync voltar, então a essa altura
	-- ele já está parado no segmento 1. Reposiciona agora, senão quem parou no
	-- segmento 30 recomeça do começo e o save inteiro não serviu pra nada.
	local character = player.Character
	if character then
		task.spawn(placeCharacter, player, character)
	end
end

--[[
	Registra uma resposta já validada pelo GateService. Avançar de segmento
	acontece SÓ aqui — é o único lugar do jogo que mexe em `segmento`.
]]
function ProgressService.registerAnswer(player: Player, correct: boolean)
	local state = states[player]
	if not state then
		return
	end

	if correct then
		state.acertos += 1
		state.streak += 1
		state.melhorStreak = math.max(state.melhorStreak, state.streak)
		state.segmento += 1
		state.tabuadaAtual = QuestionBank.tableForSegment(state.segmento)
	else
		state.erros += 1
		-- Zera a sequência, mas não tira ponto nem faz voltar segmento.
		-- Errar aqui custa uma corrida de volta, não progresso.
		state.streak = 0
	end
end

function ProgressService.init()
	local function onPlayerAdded(player: Player)
		-- NÃO REMOVA ESTA LINHA.
		-- Estado padrão já na entrada, antes de qualquer DataStore. Se o estado
		-- só nascesse no restore(), qualquer falha de rede na entrada deixaria
		-- getState() == nil, e aí o GateService retorna na primeira linha e
		-- TODAS as portas do jogo viram enfeite — sem erro no output, sem
		-- aviso, só um jogo que não responde. O DataService sobrescreve isso
		-- depois com .restore().
		--
		-- `or` e não atribuição direta: o DataService conecta em PlayerAdded
		-- antes de nós, e se o load dele resolver sem ceder a thread o
		-- restore() já criou o estado — sobrescrever aqui apagaria o
		-- progresso recém-carregado.
		states[player] = states[player] or defaultState()

		player.CharacterAdded:Connect(function(character)
			placeCharacter(player, character)
		end)
		if player.Character then
			placeCharacter(player, player.Character)
		end
	end

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	-- Limpar aqui é tarde demais pro DataService ler o estado. Ele salva no
	-- próprio PlayerRemoving dele, que roda antes desta conexão só se ele
	-- conectar primeiro — por isso o Main precisa inicializar DataService
	-- ANTES de ProgressService.
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return ProgressService
