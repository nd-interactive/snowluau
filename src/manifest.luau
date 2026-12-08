local Fs = require("@std/fs")
local Toml = require("@libs/toml")

local Manifest = {}

local MANIFEST_NAME = "snowluau.toml"

export type OptionValue = string | boolean | { string }
export type Options = { [string]: OptionValue }
export type Process = {
	name: string,
	options: Options,
}
export type Bundle = {
	input: string,
	output: string,
	options: Options,
}
export type Manifest = {
	process: { Process },
	bundle: { Bundle },
}

type UntypedTable = { [unknown]: unknown }

local function fail(message: string): never
	error(message, 0)
end

local function readStringArray(value: UntypedTable, where: string): { string }
	local count = 0
	for _ in value do
		count += 1
	end

	local array: { string } = {}
	for index = 1, count do
		local item = value[index]
		if typeof(item) == "string" then
			table.insert(array, item)
		else
			fail(`{where} must be an array of strings`)
		end
	end

	return array
end

local function readOptions(value: unknown, where: string): Options
	local options: Options = {}
	if value == nil then
		return options
	end
	if typeof(value) ~= "table" then
		fail(`{where} must be a table`)
	end

	for key, option in value :: UntypedTable do
		if typeof(key) ~= "string" then
			fail(`{where} must only have string keys`)
		elseif typeof(option) == "string" or typeof(option) == "boolean" then
			options[key] = option
		elseif typeof(option) == "table" then
			options[key] = readStringArray(option :: UntypedTable, `{where}.{key}`)
		else
			fail(`{where}.{key} must be a string, a boolean or an array of strings`)
		end
	end

	return options
end

local function readProcess(value: unknown, index: number): Process
	local where = `process[{index}]`
	if typeof(value) ~= "table" then
		fail(`{where} must be a table`)
	end

	local fields = value :: UntypedTable
	local name = fields.name

	return {
		name = if typeof(name) == "string" then name else fail(`{where}.name must be a string`),
		options = readOptions(fields.options, `{where}.options`),
	}
end

local function readProcesses(value: unknown): { Process }
	local processes: { Process } = {}
	if value == nil then
		return processes
	end
	if typeof(value) ~= "table" then
		fail("process must be an array of tables ([[process]])")
	end

	for index, entry in value :: { unknown } do
		table.insert(processes, readProcess(entry, index))
	end

	return processes
end

local function readString(fields: UntypedTable, key: string, where: string): string
	local value = fields[key]
	return if typeof(value) == "string" then value else fail(`{where}.{key} must be a string`)
end

local function readBundle(value: unknown, index: number): Bundle
	local where = `bundle[{index}]`
	if typeof(value) ~= "table" then
		fail(`{where} must be a table`)
	end

	local fields = value :: UntypedTable
	return {
		input = readString(fields, "input", where),
		output = readString(fields, "output", where),
		options = readOptions(fields.options, `{where}.options`),
	}
end

local function readBundles(value: unknown): { Bundle }
	local bundles: { Bundle } = {}
	if value == nil then
		return bundles
	end
	if typeof(value) ~= "table" then
		fail("bundle must be an array of tables ([[bundle]])")
	end

	for key in value :: UntypedTable do
		if typeof(key) ~= "number" then
			fail("bundle must be an array of tables ([[bundle]]) with input, output and options")
		end
	end

	for index, entry in value :: { unknown } do
		table.insert(bundles, readBundle(entry, index))
	end

	return bundles
end

local function parse(source: string): Manifest
	local document = Toml.deserialize(source)
	return {
		process = readProcesses(document.process),
		bundle = readBundles(document.bundle),
	}
end

function Manifest.exists(): boolean
	return Fs.exists(MANIFEST_NAME)
end

function Manifest.read(): Manifest
	if not Manifest.exists() then
		fail(`{MANIFEST_NAME}: file not found in the current directory`)
	end

	local success, result = pcall(parse, Fs.readFileToString(MANIFEST_NAME))
	if not success then
		fail(`{MANIFEST_NAME}: {result}`)
	end
	return result
end

return Manifest
