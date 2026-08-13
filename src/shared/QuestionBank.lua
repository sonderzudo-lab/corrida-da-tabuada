--!strict
-- QuestionBank
--
-- Dono único da pergunta de cada segmento.
--
-- Existe como módulo separado por um motivo concreto, não por gosto: o
-- TrackBuilder precisa dos números para pintar as portas, e o GateService
-- precisa da resposta certa para validar. Se qualquer um dos dois fosse o
-- dono, o outro teria que requerê-lo — e como o GateService já requer o
-- TrackBuilder para teleportar, o require ficaria circular e o jogo nem
-- carregaria. Com o banco aqui no Shared, os dois dependem para baixo e
-- ninguém depende do outro.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local QuestionGenerator = require(Shared:WaitForChild("QuestionGenerator"))

local QuestionBank = {}

-- A pergunta é do segmento, não do jogador: a pista é uma só, compartilhada,
-- então as portas do segmento 12 mostram os mesmos números pra todo mundo.
-- Cacheado por índice para sobreviver ao streaming — segmento destruído e
-- reconstruído volta com a mesma conta.
local questionBySegment: { [number]: QuestionGenerator.Question } = {}

--[[
	Qual tabuada cai em um dado segmento. Sobe a cada SEGMENTS_PER_TABLE
	segmentos e satura em MAX_TABLE.
]]
function QuestionBank.tableForSegment(segmentIndex: number): number
	local step = math.floor((math.max(segmentIndex, 1) - 1) / Config.SEGMENTS_PER_TABLE)
	return math.min(Config.START_TABLE + step, Config.MAX_TABLE)
end

--[[
	Pergunta autoritativa do segmento. Gera na primeira chamada e devolve
	sempre a mesma depois — inclusive para quem errou e voltou, que assim
	reencontra exatamente a conta que perdeu.
]]
function QuestionBank.getQuestion(segmentIndex: number): QuestionGenerator.Question
	local cached = questionBySegment[segmentIndex]
	if cached then
		return cached
	end

	local question = QuestionGenerator.generate(
		QuestionBank.tableForSegment(segmentIndex),
		Config.DOORS_PER_GATE
	)
	questionBySegment[segmentIndex] = question
	return question
end

return QuestionBank
