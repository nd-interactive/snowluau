local Fs = require("@std/fs")
local Toml = require("@libs/toml")

local Manifest = {}

local MANIFEST_NAME = "snowluau.toml"

export type OptionValue = string | boolean
export type ProcessOptions = { [string]: OptionValue }
export type Process = {
	name: string,
	options: ProcessOptions,
}
export type Manifest = {
	process: { Process },
}

type UntypedTable = { [unknown]: unknown }

local function fail(message: string): never
	error(`{MANIFEST_NAME}: {message}`, 0)
end

local function readOptions(value: unknown, where: string): ProcessOptions
	local options: ProcessOptions = {}
	if value == nil then
		return options
	end
	if typeof(value) ~= "table" then
		fail(`{where}.options must be a table`)
	end

	for key, option in value :: UntypedTable do
		if typeof(key) ~= "string" then
			fail(`{where}.options must only have string keys`)
		elseif typeof(option) == "string" or typeof(option) == "boolean" then
			options[key] = option
		else
			fail(`{where}.options.{key} must be a string or a boolean`)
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
		options = readOptions(fields.options, where),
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

function Manifest.read(): Manifest
	if not Fs.exists(MANIFEST_NAME) then
		fail("file not found in the current directory")
	end

	local document = Toml.deserialize(Fs.readFileToString(MANIFEST_NAME))

	return {
		process = readProcesses(document.process),
	}
end

return Manifest
