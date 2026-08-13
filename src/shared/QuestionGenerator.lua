--!strict
-- QuestionGenerator
--
-- Lógica pura de geração de perguntas de multiplicação.
-- Não requer nenhum serviço do Roblox: roda e pode ser testado isolado.
--
-- Regra de ouro dos distratores: eles precisam ser os erros que a criança
-- realmente cometeria. Se as opções forem "56, 91, 12", ela acerta por
-- eliminação sem calcular nada. Se forem "56, 48, 64", ela precisa fazer a
-- conta. Por isso os candidatos são gerados em camadas de plausibilidade e
-- sorteados priorizando as camadas mais realistas.

local QuestionGenerator = {}

export type Question = {
	a: number,
	b: number,
	answer: number,
	options: { number },
	correctIndex: number,
}

local DEFAULT_FACTOR_MIN = 1
local DEFAULT_FACTOR_MAX = 10

-- Fonte de aleatoriedade isolada, para dar pra semear em testes.
local rng = Random.new()

function QuestionGenerator.setSeed(seed: number)
	rng = Random.new(seed)
end

local function nextInt(min: number, max: number): number
	return rng:NextInteger(min, max)
end

local function shuffle<T>(list: { T }): { T }
	for i = #list, 2, -1 do
		local j = nextInt(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

local function reverseDigits(n: number): number
	local reversed = 0
	while n > 0 do
		reversed = reversed * 10 + (n % 10)
		n = math.floor(n / 10)
	end
	return reversed
end

-- Camadas de erro, da mais plausível para a menos.
local function candidateTiers(a: number, b: number, answer: number): { { number } }
	local tiers = {
		-- Linha e coluna vizinhas da tabuada: a*(b±1) e (a±1)*b.
		-- É de longe o erro mais comum: a criança conta um passo a mais ou a menos.
		{ answer - a, answer + a, answer - b, answer + b },
		-- Confusão de operação (somou em vez de multiplicar) e inversão de
		-- dígitos (7x8 = 56 vira 65). Pula a inversão quando termina em zero,
		-- porque aí ela devolve um número pequeno demais pra enganar alguém.
		{ a + b, if answer % 10 == 0 then 0 else reverseDigits(answer) },
		-- Erro de dezena.
		{ answer - 10, answer + 10 },
		-- Último recurso, só pra nunca faltar candidato.
		{ answer - 1, answer + 1, answer - 2, answer + 2 },
	}
	return tiers
end

--[[
	Gera distratores plausíveis para a * b.
	Garante: inteiros positivos, sem repetição, diferentes da resposta e —
	sempre que possível — pelo menos um abaixo e um acima da resposta, para que
	"chutar sempre no maior" não funcione.
]]
function QuestionGenerator.makeDistractors(a: number, b: number, count: number): { number }
	local answer = a * b
	local seen: { [number]: boolean } = { [answer] = true }

	-- Achata as camadas em uma lista de prioridade, embaralhando dentro de cada
	-- camada para não viciar a ordem (ex.: sempre pegar answer-a antes de answer+a).
	local pool: { number } = {}
	for _, tier in candidateTiers(a, b, answer) do
		for _, value in shuffle(tier) do
			if value > 0 and not seen[value] then
				seen[value] = true
				table.insert(pool, value)
			end
		end
	end

	local chosen: { number } = {}
	local used: { [number]: boolean } = {}

	local function take(predicate: ((number) -> boolean)?): boolean
		for _, value in pool do
			if not used[value] and (predicate == nil or predicate(value)) then
				used[value] = true
				table.insert(chosen, value)
				return true
			end
		end
		return false
	end

	-- Espalha em volta da resposta antes de completar por prioridade pura.
	if count >= 2 then
		take(function(v)
			return v < answer
		end)
		take(function(v)
			return v > answer
		end)
	end

	while #chosen < count and take(nil) do
	end

	-- Rede de segurança: com fatores minúsculos (1x1) o pool pode secar.
	local extra = 1
	while #chosen < count do
		local value = answer + extra
		if not used[value] then
			used[value] = true
			table.insert(chosen, value)
		end
		extra += 1
	end

	while #chosen > count do
		table.remove(chosen)
	end

	return chosen
end

--[[
	Gera uma pergunta da tabuada de `tableNumber`.
	`optionCount` é o total de portas do portão (resposta + distratores).
]]
function QuestionGenerator.generate(
	tableNumber: number,
	optionCount: number?,
	factorMin: number?,
	factorMax: number?
): Question
	local total = optionCount or 3
	local a = tableNumber
	local b = nextInt(factorMin or DEFAULT_FACTOR_MIN, factorMax or DEFAULT_FACTOR_MAX)
	local answer = a * b

	local options = QuestionGenerator.makeDistractors(a, b, total - 1)
	table.insert(options, answer)
	shuffle(options)

	local correctIndex = table.find(options, answer) :: number

	return {
		a = a,
		b = b,
		answer = answer,
		options = options,
		correctIndex = correctIndex,
	}
end

return QuestionGenerator
