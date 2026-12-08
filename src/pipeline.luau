local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Printer = require("@std/syntax/printer")

local Manifest = require("@src/manifest")
local Transformers = require("@src/transformers")

local Pipeline = {}

export type Options = Manifest.Options
export type ConfigOption = Transform.ConfigOption | {
	kind: "array",
	name: string,
	default: { string }?,
}
export type Step = {
	name: string,
	transformer: Transform.Migration,
	options: Options,
}
export type Failure = {
	step: Step,
	message: string,
}

type NameSet = { [string]: boolean }

local function availableTransformerNames(): string
	local names: { string } = {}
	for name in Transformers do
		table.insert(names, name)
	end
	table.sort(names)
	return table.concat(names, ", ")
end

local function findTransformer(name: string): Transform.Migration
	local transformer = Transformers[name]
	if not transformer then
		error(`Unknown transformer "{name}" (available: {availableTransformerNames()})`, 0)
	end
	return transformer
end

local function initializeStep(step: Step)
	local initialize = step.transformer.initialize
	if not initialize then
		return
	end

	local success, message = pcall(initialize, { options = step.options })
	if not success then
		error(`Failed to initialize "{step.name}": {message}`, 0)
	end
end

local function formatTraceback(message: unknown): string
	return debug.traceback(tostring(message), 2)
end

local function kindOf(value: Manifest.OptionValue): string
	return if typeof(value) == "table" then "array" else typeof(value)
end

function Pipeline.resolveOptions(name: string, options: { read [number]: ConfigOption }?, configured: Options): Options
	local resolved: Options = {}
	local declared: NameSet = {}

	for _, option in options or {} do
		declared[option.name] = true

		local value: Manifest.OptionValue? = configured[option.name]
		if value == nil then
			value = option.default
		elseif kindOf(value) ~= option.kind then
			local article = if option.kind == "array" then "an" else "a"
			error(`"{name}" option "{option.name}" must be {article} {option.kind}, got {kindOf(value)}`, 0)
		end

		if value ~= nil then
			resolved[option.name] = value
		end
	end

	for key in configured do
		if not declared[key] then
			error(`"{name}" has no option "{key}"`, 0)
		end
	end

	return resolved
end

function Pipeline.load(processes: { Manifest.Process }): { Step }
	local steps: { Step } = {}
	local listed: NameSet = {}

	for _, process in processes do
		local transformer = findTransformer(process.name)
		if transformer.initialize and listed[process.name] then
			error(`"{process.name}" can only be listed once`, 0)
		end
		listed[process.name] = true

		local step: Step = {
			name = process.name,
			transformer = transformer,
			options = Pipeline.resolveOptions(process.name, transformer.options, process.options),
		}
		initializeStep(step)
		table.insert(steps, step)
	end

	return steps
end

function Pipeline.apply(transformer: Transform.Migration, path: string, source: string, options: Options): string
	local parseresult = Syntax.parse(source)
	local result = transformer.transform({
		path = path,
		source = source,
		parseresult = parseresult,
		options = options,
	})

	if typeof(result) == "string" then
		return result
	end
	return Printer.printFile(parseresult, result)
end

local function applyStep(step: Step, path: string, source: string): string
	return Pipeline.apply(step.transformer, path, source, step.options)
end

function Pipeline.run(steps: { Step }, path: string, source: string): (string, { Failure })
	local failures: { Failure } = {}

	for _, step in steps do
		local success, result = xpcall(applyStep, formatTraceback, step, path, source)
		if success then
			source = result
		else
			table.insert(failures, {
				step = step,
				message = result,
			})
		end
	end

	return source, failures
end

return Pipeline
