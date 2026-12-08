local Writer = {}
Writer.__index = Writer

local TAB_WIDTH = 4

export type Writer = typeof(setmetatable(
	{} :: {
		parts: { string },
		indentation: number,
	},
	Writer
))

function Writer.new(): Writer
	return setmetatable({
		parts = {},
		indentation = 0,
	}, Writer)
end

function Writer.indent(self: Writer)
	self.indentation += 1
end

function Writer.dedent(self: Writer)
	self.indentation = math.max(self.indentation - 1, 0)
end

function Writer.append(self: Writer, text: string)
	table.insert(self.parts, text)
end

function Writer.append_indent(self: Writer)
	if self.indentation > 0 then
		self:append(string.rep(" ", self.indentation * TAB_WIDTH))
	end
end

function Writer.append_line(self: Writer, line: string)
	self:append_indent()
	self:append(line)
	self:append("\n")
end

function Writer.append_lines(self: Writer, lines: { string })
	for _, line in lines do
		self:append_line(line)
	end
end

function Writer.finalize(self: Writer): string
	return table.concat(self.parts)
end

return Writer
