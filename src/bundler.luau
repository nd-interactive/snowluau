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
type Unresolved = "error" | "warn" | "ignore"
type Settings = {
	exclude: { string },
	unresolved: Unresolved,
}

export type Cache = { [string]: Syntax.CstParseResult }
export type Result = {
	source: string,
	modules: { Path.Path },
	warnings: { string },
}

Bundler.options = {
	{
		kind = "array",
		name = "exclude",
		default = { "@lute/", "@std/" },
	},
	{
		kind = "string",
		name = "unresolved",
		default = "error",
	},
} :: { Pipeline.ConfigOption }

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

local function readSettings(options: Pipeline.Options): Settings
	local unresolved = options.unresolved
	if unresolved ~= "error" and unresolved ~= "warn" and unresolved ~= "ignore" then
		error(`"bundle" option "unresolved" must be "error", "warn" or "ignore", got "{unresolved}"`, 0)
	end

	return {
		exclude = options.exclude :: { string },
		unresolved = unresolved :: Unresolved,
	}
end

local function isExcluded(settings: Settings, require_path: string): boolean
	for _, prefix in settings.exclude do
		if string.sub(require_path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function reportUnresolved(settings: Settings, warnings: { string }, module_name: string, message: string)
	if settings.unresolved == "error" then
		error(`{module_name}: {message}`, 0)
	elseif settings.unresolved == "warn" then
		table.insert(warnings, `{module_name}: {message}`)
	end
end

local function trim(text: string): string
	return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

local function parseModule(cache: Cache, path: Path.Path, module_name: string): Syntax.CstParseResult
	local key = Path.format(path)
	local cached = cache[key]
	if cached then
		return cached
	end

	local success, result = pcall(function()
		return Syntax.parse(Pipeline.apply(RemoveTypes, key, Fs.readFileToString(path), {}))
	end)
	if not success then
		error(`{module_name}: {result}`, 0)
	end

	cache[key] = result
	return result
end

function Bundler.newCache(): Cache
	return {}
end

-- Pass the same cache to bundles of one project so modules they share are parsed once.
function Bundler.bundle(root: Path.Path, options: Pipeline.Options?, cache: Cache?): Result
	local settings = readSettings(options or Pipeline.resolveOptions("bundle", Bundler.options, {}))
	local modules_cache = cache or Bundler.newCache()
	local cwd = Process.cwd()
	local visited: ModuleNameSet = {}
	local pending: { Path.Path } = { root }
	local modules: { Path.Path } = {}
	local warnings: { string } = {}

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
		table.insert(modules, path)

		local parseresult = parseModule(modules_cache, path, module_name)

		local replacements = Query.findAllFromRoot(parseresult, Utils.isRequireCall)
			:replace(function(call: Syntax.CstExprCall): string?
				local literal = unwrapStringLiteral(call.arguments[1])
				if not literal then
					reportUnresolved(settings, warnings, module_name, `cannot bundle dynamic {trim(Printer.printNode(call))}`)
					return nil
				end

				local require_path = literal.value.text
				if isExcluded(settings, require_path) then
					return nil
				end

				local success, resolved = pcall(Luau.resolveModule, require_path, path)
				if not success then
					local reason = string.gsub(tostring(resolved), "^[^:\n]*:%d+: ", "")
					reportUnresolved(settings, warnings, module_name, `cannot resolve require({quote(require_path)}): {reason}`)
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

	return {
		source = writer:finalize(),
		modules = modules,
		warnings = warnings,
	}
end

return Bundler
