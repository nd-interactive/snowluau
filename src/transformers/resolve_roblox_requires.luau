local Transform = require("@transform")
local Process = require("@std/process")
local Path = require("@std/path")
local Luau = require("@std/luau")
local Syntax = require("@std/syntax")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

local Sourcemap = require("@src/sourcemap")

type IndexStyle = "string" | "find_first_child" | "wait_for_child"
type Options = {
	index_style: IndexStyle,
}
type RequireArgumentsByFilePath = { [string]: string }
type InstanceReferences = { [Sourcemap.Sourcemap]: string }

local require_arguments_by_file_path: RequireArgumentsByFilePath? = nil

local function isIndexStyle(value: string): boolean
	return value == "string" or value == "find_first_child" or value == "wait_for_child"
end

local function normalizeSeparators(path: string): string
	return (string.gsub(path, "\\", "/"))
end

local function serviceReference(name: string, index_style: IndexStyle): string
	if index_style == "string" then
		return `@game/{name}`
	else
		return `game:GetService({string.format("%q", name)})`
	end
end

local function childReference(parent: string, name: string, index_style: IndexStyle): string
	if index_style == "string" then
		return `{parent}/{name}`
	elseif index_style == "find_first_child" then
		return `{parent}:FindFirstChild({string.format("%q", name)})`
	else
		return `{parent}:WaitForChild({string.format("%q", name)})`
	end
end

local function requireArgument(reference: string, index_style: IndexStyle): string
	if index_style == "string" then
		return string.format("%q", reference)
	else
		return reference
	end
end

local function buildRequireArguments(sourcemap: Sourcemap.Sourcemap, index_style: IndexStyle): RequireArgumentsByFilePath
	local references: InstanceReferences = {}
	local arguments: RequireArgumentsByFilePath = {}
	local pending: { Sourcemap.Sourcemap } = {}

	for _, service in sourcemap.children or {} do
		references[service] = serviceReference(service.name, index_style)
		table.insert(pending, service)
	end

	while #pending > 0 do
		local node = table.remove(pending) :: Sourcemap.Sourcemap
		local reference = references[node]

		for _, file_path in node.filePaths or {} do
			arguments[normalizeSeparators(file_path)] = requireArgument(reference, index_style)
		end

		for _, child in node.children or {} do
			references[child] = childReference(reference, child.name, index_style)
			table.insert(pending, child)
		end
	end

	return arguments
end

local transformer: Transform.Migration = {
	options = {
		{
			kind = "string",
			name = "index_style",
			default = "string",
		},
	},
	initialize = function(context: Transform.InitializationContext<Options>)
		local index_style = context.options.index_style
		if not isIndexStyle(index_style) then
			error(`index_style must be "string", "find_first_child" or "wait_for_child", got "{index_style}"`, 0)
		end

		require_arguments_by_file_path = buildRequireArguments(Sourcemap.read(), index_style)
	end,
	transform = function(context: Transform.Context<Options>)
		local arguments_by_file_path =
			assert(require_arguments_by_file_path, "resolve_roblox_requires was used before it was initialized")
		local cwd = Process.cwd()

		local function resolveRequire(call: Syntax.CstExprCall): string?
			local first_argument = call.arguments[1]
			local literal = if first_argument then Utils.isExprConstantString(first_argument) else nil
			if not literal then
				return nil
			end

			local success, resolved_path = pcall(Luau.resolveModule, literal.value.text, context.path)
			if not success then
				return nil
			end

			local file_path = normalizeSeparators(Path.format(Path.relative(cwd, resolved_path)))
			local argument = arguments_by_file_path[file_path]
			return if argument then `require({argument})` else nil
		end

		return Query.findAllFromRoot(context.parseresult, Utils.isRequireCall):replace(resolveRequire)
	end,
}

return transformer
