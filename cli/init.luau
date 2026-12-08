local CLIBuilder = require("@pkgs/cli_builder")

local Fs = require("@std/fs")
local Path = require("@std/path")
local Platform = require("@std/system/platform")
local Process = require("@std/process")

local Bundler = require("@src/bundler")
local Manifest = require("@src/manifest")
local Pipeline = require("@src/pipeline")

local Watch = require("@libs/watch")

local NAME = "snowluau"
local VERSION = "0.1.0"

local function keepCase(text: string): string
	return text
end

local comparablePathText: (string) -> string = if Platform.win32 or Platform.macos then string.lower else keepCase

local function isLuauFile(path: Path.Path): boolean
	local extension = Path.extname(path)
	return extension == ".lua" or extension == ".luau"
end

local function removeOutput(path: Path.Path)
	if not Fs.exists(path) then
		return
	end

	if Fs.type(path) == "dir" then
		Fs.removeDirectory(path, { recursive = true })
	else
		Fs.remove(path)
	end
end

local function countSharedParts(a: Path.Path, b: Path.Path): number
	local success, relative = pcall(Path.relative, comparablePathText(Path.format(a)), comparablePathText(Path.format(b)))
	if not success then
		return 0
	end

	local shared = #a.parts
	for _, part in relative.parts do
		if part ~= ".." then
			break
		end
		shared -= 1
	end
	return shared
end

local function assertNoSymbolicLinkAfter(path: Path.Path, shared_parts: number)
	local current = path
	for index = #path.parts, shared_parts + 1, -1 do
		local parent = Path.dirname(current)
		if Fs.exists(parent) and Fs.type(parent) == "dir" then
			for _, entry in Fs.listDirectory(parent) do
				local is_this_part = comparablePathText(entry.name) == comparablePathText(path.parts[index])
				if is_this_part and entry.type == "link" then
					error(`Cannot check input and output overlap through symbolic link "{Path.format(current)}"`, 0)
				end
			end
		end
		current = Path.parse(parent)
	end
end

local function assertPathsDoNotOverlap(input: Path.Path, output: Path.Path)
	local shared_parts = countSharedParts(input, output)
	if shared_parts == #input.parts or shared_parts == #output.parts then
		error("Input and output paths must not overlap", 0)
	end

	assertNoSymbolicLinkAfter(input, shared_parts)
	assertNoSymbolicLinkAfter(output, shared_parts)
end

local function processEntry(steps: { Pipeline.Step }, input: Path.Path, output: Path.Path, path: Path.Path)
	local entry_type = Fs.type(path)
	local output_path = Path.join(output, Path.relative(input, path))

	local is_dir = entry_type == "dir"
	local output_is_dir = Fs.exists(output_path) and Fs.type(output_path) == "dir"
	if Fs.exists(output_path) and is_dir ~= output_is_dir then
		removeOutput(output_path)
	end

	if is_dir then
		Fs.createDirectory(output_path, { makeParents = true })
	elseif entry_type == "file" and isLuauFile(path) then
		local formatted_path = Path.format(path)
		local source, failures = Pipeline.run(steps, formatted_path, Fs.readFileToString(path))
		for _, failure in failures do
			print(`Failed to apply "{failure.step.name}" to "{formatted_path}":\n\n{failure.message}`)
		end
		Fs.writeStringToFile(output_path, source)
	else
		Fs.copy(path, output_path)
	end
end

local function processAll(input: Path.Path, output: Path.Path, clear_output: boolean)
	local steps = Pipeline.load(Manifest.read().process)
	if clear_output then
		removeOutput(output)
	end

	local start = os.clock()
	local walker = Fs.walk(input, { recursive = true })
	local path = walker()
	while path do
		processEntry(steps, input, output, path)
		path = walker()
	end

	print(string.format("Processed in %.3fs", os.clock() - start))
end

local function applyChanges(input: Path.Path, output: Path.Path, changes: { Watch.Change })
	local needs_processing = false
	for _, change in changes do
		if change.kind == "removed" then
			removeOutput(Path.join(output, Path.relative(input, change.path)))
		else
			needs_processing = true
		end
	end

	if needs_processing then
		processAll(input, output, false)
	end
end

local function printError(message: unknown)
	print(`error: {message}`)
end

local function runOrExit(callback: () -> ())
	local success, message = pcall(callback)
	if not success then
		printError(message)
		Process.exit(1)
	end
end

local function processCommand(input: string, output: string, watch: boolean)
	local input_path = Path.resolve(input)
	local output_path = Path.resolve(output)

	runOrExit(function()
		assertPathsDoNotOverlap(input_path, output_path)
		processAll(input_path, output_path, true)
	end)

	if watch then
		Watch.watch(input_path, function(changes: { Watch.Change })
			local success, message = pcall(applyChanges, input_path, output_path, changes)
			if not success then
				printError(message)
			end
		end)
	end
end

type BundleJob = {
	bundle: Manifest.Bundle,
	output_path: Path.Path,
	source: string,
}

local function comparableKey(path: Path.Path): string
	return comparablePathText(Path.format(path))
end

local function buildBundles(bundles: { Manifest.Bundle }): ({ BundleJob }, { string })
	local cache = Bundler.newCache()
	local jobs: { BundleJob } = {}
	local warnings: { string } = {}
	local seen_warnings: { [string]: boolean } = {}
	local source_files: { [string]: boolean } = {}

	for index, bundle in bundles do
		local input_path = Path.resolve(bundle.input)
		if not Fs.exists(input_path) or Fs.type(input_path) ~= "file" then
			error(`bundle[{index}].input "{bundle.input}" is not a file`, 0)
		end

		local options = Pipeline.resolveOptions(`bundle[{index}]`, Bundler.options, bundle.options)
		local success, result = pcall(Bundler.bundle, input_path, options, cache)
		if not success then
			error(`Failed to bundle "{bundle.input}": {result}`, 0)
		end

		for _, module in result.modules do
			source_files[comparableKey(module)] = true
		end
		for _, warning in result.warnings do
			if not seen_warnings[warning] then
				seen_warnings[warning] = true
				table.insert(warnings, warning)
			end
		end

		table.insert(jobs, {
			bundle = bundle,
			output_path = Path.resolve(bundle.output),
			source = result.source,
		})
	end

	local outputs: { [string]: number } = {}
	for index, job in jobs do
		local key = comparableKey(job.output_path)
		if source_files[key] then
			error(`bundle[{index}].output "{job.bundle.output}" would overwrite a bundled source file`, 0)
		end
		local other = outputs[key]
		if other then
			error(`bundle[{other}] and bundle[{index}] have the same output "{job.bundle.output}"`, 0)
		end
		outputs[key] = index
	end

	return jobs, warnings
end

local function bundleCommand()
	runOrExit(function()
		local manifest = Manifest.read()
		if #manifest.bundle == 0 then
			error("snowluau.toml has no [[bundle]] entries", 0)
		end

		local steps = Pipeline.load(manifest.process)
		local start = os.clock()
		local jobs, warnings = buildBundles(manifest.bundle)
		for _, warning in warnings do
			print(`warning: {warning}`)
		end

		for _, job in jobs do
			local source, failures = Pipeline.run(steps, Path.format(job.output_path), job.source)
			for _, failure in failures do
				print(`Failed to apply "{failure.step.name}" to "{job.bundle.output}":\n\n{failure.message}`)
			end

			local output_directory = Path.dirname(job.output_path)
			if not Fs.exists(output_directory) then
				Fs.createDirectory(output_directory, { makeParents = true })
			end
			Fs.writeStringToFile(job.output_path, source)
		end

		print(string.format("Bundled in %.3fs", os.clock() - start))
	end)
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
			local arguments = context.commandArguments
			processCommand(arguments.input, arguments.output, context.commandOptions.watch == true)
		end)
		:build())
	:addCommand(CLIBuilder.command
		.new()
		:setName("bundle")
		:setDescription("Bundle the scripts defined in snowluau.toml.")
		:setCallback(function()
			bundleCommand()
		end)
		:build())
	:run({ select(2, ...) })
