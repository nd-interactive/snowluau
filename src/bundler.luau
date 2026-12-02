local Luau = require("@std/luau")
local Path = require("@std/path")
local Fs = require("@std/fs")
local Syntax = require("@std/syntax")
local Parser = require("@std/syntax/parser")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")
local Printer = require("@std/syntax/printer")
local Process = require("@std/process")

local Writer = require("@libs/writer")
local RemoveTypes = require("@src/transformers/remove_types")

local Bundler = {}

local REQUIRE_FUNCTION = "__SNOWLUAU_REQUIRE"
local MODULE_CACHE = "__SNOWLUAU_MODULE_CACHE"
local MODULES = "__SNOWLUAU_MODULES"

local TABLE_DEFINITION_SNIIPET = string.format(
	[[
local %s = {}
local %s = {}
]],
	MODULE_CACHE,
	MODULES
)

local REQUIRE_FUNCTION_SNIPPET = string.format(
	[[
local function %s(requirepath: string, ...): any
    if %s[requirepath] == nil then
        %s[requirepath] = %s[requirepath](...)
    end

    return %s[requirepath]
end
]],
	REQUIRE_FUNCTION,
	MODULE_CACHE,
	MODULE_CACHE,
	MODULES,
	MODULE_CACHE
)

local function removeTypes(source)
	return RemoveTypes.transform({
		path = nil :: any,
		parseresult = Parser.parse(source),
		source = source,
		options = {},
	}) :: string
end

function Bundler.bundle(root: Path.Path): string
	local visited = {}
	local traversal = { root }

	local cwd = Process.cwd()
	local writer = Writer.new()

	writer:append_line("--!nocheck")
	writer:append_line(TABLE_DEFINITION_SNIIPET)
	writer:append_line(REQUIRE_FUNCTION_SNIPPET)

	while next(traversal) do
		local path = assert(table.remove(traversal))
		local module_name = Path.format(Path.relative(cwd, path))

		if visited[module_name] then
			continue
		end
		visited[module_name] = true

		local source = Fs.readFileToString(path)
		local context = Parser.parse(removeTypes(source))

		local replacements = Query.findAllFromRoot(context, Utils.isRequireCall)
			:replace(function(cstRequireCall: Syntax.CstExprCall)
				local argument: Syntax.CstExpr? = cstRequireCall.arguments[1]
				while argument and argument.tag == "group" do
					argument = argument.expression
				end
				if not argument or argument.tag ~= "string" then
					return nil
				end

				local success, resolved_path = pcall(Luau.resolveModule, argument.value.text, path)

				if not success then
					return nil
				end

				local dependency = Path.resolve(resolved_path)
				table.insert(traversal, dependency)
				local name = string.format("%q", Path.format(Path.relative(cwd, dependency)))
				return `{REQUIRE_FUNCTION}({name})`
			end)

		local replaced = Printer.printFile(context, replacements)
		writer:append_line(`{MODULES}[{string.format("%q", module_name)}] = function(...)`)
		writer:append_line(replaced)
		writer:append_line("end")
	end

	writer:append_line(`return {REQUIRE_FUNCTION}({string.format("%q", Path.format(Path.relative(cwd, root)))}, ...)`)

	return writer:finalize()
end

return Bundler
