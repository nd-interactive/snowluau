local Luau = require("@std/luau")
local Path = require("@std/path")
local Fs = require("@std/fs")
local Process = require("@std/process")
local Syntax = require("@std/syntax")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")
local Printer = require("@std/syntax/printer")

local Writer = require("@libs/writer")
local Pipeline = require("@src/pipeline")
local RemoveTypes = require("@src/transformers/remove_types")

local Bundler = {}

type ModuleNameSet = { [string]: boolean }

local REQUIRE_FUNCTION = "__SNOWLUAU_REQUIRE"
local MODULE_CACHE = "__SNOWLUAU_MODULE_CACHE"
local MODULES = "__SNOWLUAU_MODULES"

local PRELUDE = string.format(
	[[
local %s = {}
local %s = {}

local function %s(requirepath: string, ...): any
    if %s[requirepath] == nil then
        %s[requirepath] = %s[requirepath](...)
    end

    return %s[requirepath]
end
]],
	MODULE_CACHE,
	MODULES,
	REQUIRE_FUNCTION,
	MODULE_CACHE,
	MODULE_CACHE,
	MODULES,
	MODULE_CACHE
)

local function quote(text: string): string
	return string.format("%q", text)
end

local function unwrapStringLiteral(expression: Syntax.CstExpr?): Syntax.CstExprConstantString?
	while expression and expression.tag == "group" do
		expression = expression.expression
	end
	return if expression then Utils.isExprConstantString(expression) else nil
end

function Bundler.bundle(root: Path.Path): string
	local cwd = Process.cwd()
	local visited: ModuleNameSet = {}
	local pending: { Path.Path } = { root }

	local writer = Writer.new()
	writer:append_line("--!nocheck")
	writer:append_line(PRELUDE)

	while #pending > 0 do
		local path = table.remove(pending) :: Path.Path
		local module_name = Path.format(Path.relative(cwd, path))
		if visited[module_name] then
			continue
		end
		visited[module_name] = true

		local source = Pipeline.apply(RemoveTypes, Path.format(path), Fs.readFileToString(path), {})
		local parseresult = Syntax.parse(source)

		local replacements = Query.findAllFromRoot(parseresult, Utils.isRequireCall)
			:replace(function(call: Syntax.CstExprCall): string?
				local literal = unwrapStringLiteral(call.arguments[1])
				if not literal then
					return nil
				end

				local success, resolved = pcall(Luau.resolveModule, literal.value.text, path)
				if not success then
					return nil
				end

				local dependency = Path.resolve(resolved)
				table.insert(pending, dependency)
				return `{REQUIRE_FUNCTION}({quote(Path.format(Path.relative(cwd, dependency)))})`
			end)

		writer:append_line(`{MODULES}[{quote(module_name)}] = function(...)`)
		writer:append_line(Printer.printFile(parseresult, replacements))
		writer:append_line("end")
	end

	writer:append_line(`return {REQUIRE_FUNCTION}({quote(Path.format(Path.relative(cwd, root)))}, ...)`)

	return writer:finalize()
end

return Bundler
