local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Types = require("@std/syntax/types")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

type NameSet = { [string]: boolean }
type NewNames = { [Syntax.CstLocal]: string }
type NameGenerator = () -> string

local function createNameGenerator(reserved_names: NameSet): NameGenerator
	local counter = 0
	return function(): string
		local name
		repeat
			counter += 1
			name = string.format("v_%04d", counter)
		until not reserved_names[name]
		return name
	end
end

local transformer: Transform.Migration = {
	transform = function(context: Transform.Context)
		local parseresult = context.parseresult
		local replacements: Types.Replacements = {}
		local reserved_names: NameSet = {}
		local type_prefixes: NameSet = {}
		local new_names: NewNames = {}

		Query.findAllFromRoot(parseresult, Utils.isExprGlobal):forEach(function(global: Syntax.CstExprGlobal)
			reserved_names[global.name.text] = true
		end)
		Query.findAllFromRoot(parseresult, Utils.isTypeReference):forEach(function(reference: Syntax.CstTypeReference)
			local prefix = reference.prefix
			if prefix then
				type_prefixes[prefix.text] = true
				reserved_names[prefix.text] = true
			end
		end)

		local nextName = createNameGenerator(reserved_names)
		Query.findAllFromRoot(parseresult, Utils.isLocal):forEach(function(cst_local: Syntax.CstLocal)
			local new_name = nextName()
			local name: Syntax.CstToken? = cst_local.name
			if name and not type_prefixes[name.text] then
				new_names[cst_local] = new_name
				replacements[name] = new_name
			end
		end)
		Query.findAllFromRoot(parseresult, Utils.isExprLocal):forEach(function(expr_local: Syntax.CstExprLocal)
			local new_name = new_names[expr_local["local"]]
			if new_name then
				replacements[expr_local.token] = new_name
			end
		end)

		return replacements
	end,
}

return transformer
