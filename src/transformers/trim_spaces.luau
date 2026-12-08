local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

type LineSet = { [number]: boolean }

local function stringLocation(node: Syntax.CstNode): Syntax.Span?
	local literal = Utils.isExprConstantString(node) or Utils.isExprInterpString(node) or Utils.isTypeSingletonString(node)
	return if literal then literal.location else nil
end

local transformer: Transform.Migration = {
	transform = function(context: Transform.Context)
		local lines_keeping_leading_spaces: LineSet = {}
		local lines_keeping_trailing_spaces: LineSet = {}

		Query.findAllFromRoot(context.parseresult, stringLocation):forEach(function(location: Syntax.Span)
			for line = location.beginLine, location.endLine - 1 do
				lines_keeping_trailing_spaces[line] = true
				lines_keeping_leading_spaces[line + 1] = true
			end
		end)

		local lines = string.split(context.source, "\n")
		for index, line in lines do
			if not lines_keeping_leading_spaces[index] then
				line = string.gsub(line, "^%s+", "")
			end
			if not lines_keeping_trailing_spaces[index] then
				line = string.gsub(line, "%s+$", "")
			end
			lines[index] = line
		end

		return table.concat(lines, "\n")
	end,
}

return transformer
