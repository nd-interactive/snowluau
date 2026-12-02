local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Types = require("@std/syntax/types")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

local transformer: Transform.Migration = {
	transform = function(context: Transform.Context<{ [any]: any }>)
		local steps = 0
		local reserved = {}
		local type_prefixes = {}
		local local_names = {}
		local replacements: Types.Replacements = {}

		Query.findAllFromRoot(context.parseresult, Utils.isExprGlobal):forEach(function(node)
			reserved[node.name.text] = true
		end)
		Query.findAllFromRoot(context.parseresult, Utils.isTypeReference):forEach(function(node)
			if node.prefix then
				type_prefixes[node.prefix.text] = true
				reserved[node.prefix.text] = true
			end
		end)

		Query.findAllFromRoot(context.parseresult, Utils.isLocal):forEach(function(cstLocal: Syntax.CstLocal)
			local new_name
			repeat
				steps += 1
				new_name = `v_{string.format("%04d", steps)}`
			until not reserved[new_name]

			local name = cstLocal.name
			if name and not type_prefixes[name.text] then
				local_names[cstLocal] = new_name
				replacements[name] = new_name
			end
		end)
		Query.findAllFromRoot(context.parseresult, Utils.isExprLocal):forEach(function(cstExprLocal: Syntax.CstExprLocal)
			replacements[cstExprLocal.token] = local_names[cstExprLocal["local"]]
		end)

		return replacements
	end,
}

return transformer
