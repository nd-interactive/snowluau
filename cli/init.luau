local CLIBuilder = require("@pkgs/cli_builder")

local Path = require("@std/path")
local Fs = require("@std/fs")
local Platform = require("@std/system/platform")
local Printer = require("@std/syntax/printer")
local Syntax = require("@std/syntax")
local Transform = require("@transform")

local Transformers = require("@src/transformers")
local Bundler = require("@src/bundler")
local Manifest = require("@src/manifest")

local Watch = require("@libs/watch")

local NAME = "snowluau"
local VERSION = "0.1.0"

local function removeOutput(path: Path.Path)
	if Fs.exists(path) then
		if Fs.type(path) == "dir" then
			Fs.removeDirectory(path, { recursive = true })
		else
			Fs.remove(path)
		end
	end
end

local function checkOutputPath(input: Path.Path, output: Path.Path)
	local pathKey = if Platform.win32 or Platform.macos then string.lower else function(path: string)
		return path
	end
	local comparable, relative = pcall(Path.relative, pathKey(Path.format(input)), pathKey(Path.format(output)))
	local common = 0
	if comparable then
		common = #input.parts
		for _, part in relative.parts do
			if part ~= ".." then
				break
			end
			common -= 1
		end
	end
	if common == #input.parts or common == #output.parts then
		error("Input and output paths must not overlap")
	end

	-- A symlink after the common path can hide an overlap.
	for _, path in { input, output } do
		for index = #path.parts, common + 1, -1 do
			local parent = Path.dirname(path)
			if Fs.exists(parent) and Fs.type(parent) == "dir" then
				for _, entry in Fs.listDirectory(parent) do
					if entry.type == "link" and pathKey(entry.name) == pathKey(path.parts[index]) then
						error(`Cannot check input and output overlap through symbolic link "{Path.format(path)}"`)
					end
				end
			end
			path = Path.parse(parent)
		end
	end
end

local function transform(input: Path.Path, output: Path.Path, clear_output: boolean?)
	local manifest: Manifest.Manifest = Manifest.readManifest()

	local walker = Fs.walk(input, { recursive = true })
	local path = walker()
	if clear_output then
		removeOutput(output)
	end

	local start = os.clock()

	while path do
		local type = Fs.type(path)
		local ext = Path.extname(path)
		local output_path = Path.join(output, Path.relative(input, path))
		if Fs.exists(output_path) and (Fs.type(output_path) == "dir") ~= (type == "dir") then
			removeOutput(output_path)
		end

		if type == "dir" then
			Fs.createDirectory(output_path, { makeParents = true })
		elseif type == "file" and (ext == ".lua" or ext == ".luau") then
			local source = Fs.readFileToString(path)

			for _, process: Manifest.Process in manifest.process do
				-- LUAU FIXEME: really idk how to resolve this type error.
				local transformer = (Transformers :: any)[process.name] :: Transform.Migration
				local options: { [unknown]: unknown } = {}

				if transformer.options then
					for _, config_option in transformer.options do
						options[config_option.name] = process.options and process.options[config_option.name]
							or config_option.default
					end
				end

				-- TODO: xpcall is confusing type solves.
				local success, message = xpcall(
					function()
						if transformer.initialize then
							transformer.initialize({
								options = options,
							})
						end

						local parseresult = Syntax.parse(source)
						local replacements = transformer.transform({
							path = Path.format(path :: any), -- this too. inline(?) function confusing this. idk.
							source = source,
							parseresult = parseresult,
							options = options,
						})
						if typeof(replacements) == "string" then
							source = replacements
						else
							source = Printer.printFile(parseresult, replacements)
						end
					end :: any,
					debug.traceback :: any
				)

				if not success then
					print(`Failed to transform "{Path.format(path)}" to "{process.name}":\n\n{message}`)
				end
			end

			Fs.writeStringToFile(output_path, source)
		else
			Fs.copy(path, output_path)
		end

		path = walker()
	end

	print("processing took " .. tostring(os.clock() - start) .. "s")
end

CLIBuilder.cli
	.new()
	:setName(NAME)
	:setVersion(VERSION)
	:setDescription("Luau transformer/bundler")
	:setGitRepository("https://github.com/nd-interactive/snowluau")
	:addCommand(CLIBuilder.command
		.new()
		:setName("process")
		:setDescription("Process transforms.")
		:addOption(
			CLIBuilder.option
				.new()
				:setName("watch")
				:addAlias("w")
				:setDescription("Watch changes")
				:setType("boolean")
				:setDefaultValue(false)
				:build()
		)
		:addArgument(
			CLIBuilder.argument
				.new()
				:setName("input")
				:setDescription("Path to input")
				:setType("string")
				:setRequired(true)
				:build()
		)
		:addArgument(
			CLIBuilder.argument
				.new()
				:setName("output")
				:setDescription("Path to output")
				:setType("string")
				:setRequired(true)
				:build()
		)
		:setCallback(function(context)
			local commandArguments = context.commandArguments
			local optionArguments = context.commandOptions

			local input = commandArguments.input
			local output = commandArguments.output

			local input_path = Path.resolve(input)
			local output_path = Path.resolve(output)

			checkOutputPath(input_path, output_path)
			transform(input_path, output_path, true)
			if optionArguments.watch then
				Watch.watch(input_path, function(path: Path.Path, change: Watch.Change)
					if change.changed or change.created then
						transform(input_path, output_path)
					elseif change.removed then
						removeOutput(Path.join(output_path, Path.relative(input_path, path)))
					end
				end)
			end
		end)
		:build())
	:addCommand(CLIBuilder.command
		.new()
		:setName("bundle")
		:setDescription("Bundle script into single file from root.")
		:addArgument(
			CLIBuilder.argument
				.new()
				:setName("input")
				:setDescription("Path to input")
				:setType("string")
				:setRequired(true)
				:build()
		)
		:addArgument(
			CLIBuilder.argument
				.new()
				:setName("output")
				:setDescription("Path to output")
				:setType("string")
				:setRequired(true)
				:build()
		)
		:setCallback(function(context)
			local commandArguments = context.commandArguments
			--local optionArguments = context.commandOptions

			local input = commandArguments.input
			local output = commandArguments.output

			local input_path = Path.resolve(input)
			local output_path = Path.resolve(output)

			Fs.writeStringToFile(output_path, Bundler.bundle(input_path))
		end)
		:build())
	:run({ select(2, ...) })
