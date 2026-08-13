--!strict
-- DataService
--
-- Persistência do progresso. Duas regras acima de tudo:
--
-- 1. O jogo NUNCA depende disto pra funcionar. Se o DataStore estiver fora,
--    a criança joga a sessão inteira normalmente e só não guarda.
-- 2. Nunca gravar por cima do progresso real por causa de um erro de leitura.
--    Quem não carregou direito não salva. Perder uma sessão é ruim; apagar
--    trinta segmentos que a criança levou uma semana pra vencer é inaceitável.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local ProgressService = require(script.Parent:WaitForChild("ProgressService"))

local STORE_NAME = "TabuadaProgresso_v1"
local KEY_PREFIX = "p_"

local DataService = {}

-- GetDataStore LEVANTA ERRO quando o lugar não foi publicado ou o acesso à API
-- está desligado — que é o padrão no Studio. Fora de pcall, esse erro derruba
-- o require deste módulo, que derruba o Main, que nunca chama
-- TrackBuilder.init(): o mapa não é construído e o jogo abre vazio, com o
-- cliente inicializando normalmente e nenhuma pista para o motivo.
local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[DataService] DataStore indisponível, rodando sem salvar: {result}`)
	end
end

-- Quem está aqui não pode ser salvo em hipótese alguma nesta sessão.
local blocked: { [Player]: boolean } = {}
local lastSaveAt: { [Player]: number } = {}

local function keyFor(player: Player): string
	return KEY_PREFIX .. player.UserId
end

function DataService.load(player: Player)
	if not store then
		-- Sem DataStore: joga com o estado padrão que o ProgressService já
		-- criou, e nada é gravado.
		blocked[player] = true
		return
	end

	local ok, result = pcall(function()
		return (store :: DataStore):GetAsync(keyFor(player))
	end)

	if not ok then
		blocked[player] = true
		warn(`[DataService] falha ao carregar {player.Name}, salvamento desativado: {result}`)
		return
	end

	blocked[player] = nil
	-- result pode ser nil (jogador novo) — o restore trata isso.
	ProgressService.restore(player, result)
end

function DataService.save(player: Player)
	if not store or blocked[player] then
		return
	end

	local state = ProgressService.getState(player)
	if not state then
		return
	end

	-- Cópia rasa: o DataStore não aceita a tabela viva com metatables nem
	-- tolera que ela mude durante a serialização.
	local payload = {
		segmento = state.segmento,
		acertos = state.acertos,
		erros = state.erros,
		melhorStreak = state.melhorStreak,
	}

	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old)
			-- Progresso aqui só anda pra frente. Se o que está gravado já é
			-- maior, é save de outro servidor mais adiantado — não regride.
			if typeof(old) == "table" and typeof(old.segmento) == "number" and old.segmento > payload.segmento then
				return old
			end
			return payload
		end)
	end)

	if ok then
		lastSaveAt[player] = os.clock()
	else
		warn(`[DataService] falha ao salvar {player.Name}: {err}`)
	end
end

function DataService.init()
	local function onPlayerAdded(player: Player)
		-- task.spawn porque GetAsync cede a thread: sem isso o carregamento de
		-- um jogador atrasa a entrada dos outros.
		task.spawn(DataService.load, player)
	end

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	-- Precisa estar conectado ANTES do PlayerRemoving do ProgressService, que
	-- limpa o estado. Conexões disparam na ordem em que foram criadas, por
	-- isso o Main inicializa este serviço primeiro.
	Players.PlayerRemoving:Connect(function(player)
		DataService.save(player)
		blocked[player] = nil
		lastSaveAt[player] = nil
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			DataService.save(player)
		end
	end)

	-- Autosave. Protege contra crash do servidor, que não dispara nem
	-- PlayerRemoving nem BindToClose.
	task.spawn(function()
		while true do
			task.wait(Config.SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if os.clock() - (lastSaveAt[player] or 0) >= Config.SAVE_INTERVAL then
					DataService.save(player)
				end
			end
		end
	end)
end

return DataService
