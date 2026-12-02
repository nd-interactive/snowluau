local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

local transformer: Transform.Migration = {
	transform = function(context: Transform.Context<{ [any]: any }>)
		local keep_leading = {}
		local keep_trailing = {}
		Query.findAllFromRoot(context.parseresult, function(node): Syntax.Span?
			local literal = Utils.isExprConstantString(node) or Utils.isExprInterpString(node)
				or Utils.isTypeSingletonString(node)
			return if literal then literal.location else nil
		end):forEach(function(location)
			for line = location.beginLine, location.endLine - 1 do
				keep_trailing[line] = true
				keep_leading[line + 1] = true
			end
		end)

		local lines = string.split(context.source, "\n")
		for index, line in lines do
			if not keep_leading[index] then
				line = string.gsub(line, "^%s+", "")
			end
			if not keep_trailing[index] then
				line = string.gsub(line, "%s+$", "")
			end
			lines[index] = line
		end

		return table.concat(lines, "\n")
	end,
}

return transformer
