local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")

type Options = {
	keep_directives: boolean,
	keep_attributes: boolean,
}

type Range = {
	start: number,
	stop: number,
}

type Cut = Range & {
	filler: string,
}

local SPACE = string.byte(" ")
local TAB = string.byte("\t")
local LINE_FEED = string.byte("\n")
local CARRIAGE_RETURN = string.byte("\r")

local function isSpaceOrTab(source: string, index: number): boolean
	local byte = string.byte(source, index)
	return byte == SPACE or byte == TAB
end

local function isLineBreak(source: string, index: number): boolean
	local byte = string.byte(source, index)
	return byte == LINE_FEED or byte == CARRIAGE_RETURN
end

local function isOnlySpacesOrTabs(source: string, start: number, stop: number): boolean
	for index = start, stop - 1 do
		if not isSpaceOrTab(source, index) then
			return false
		end
	end
	return true
end

local function startOfSpacesBefore(source: string, index: number, lowest: number): number
	local start = index
	while start > lowest and isSpaceOrTab(source, start - 1) do
		start -= 1
	end
	return start
end

local function endOfSpacesAfter(source: string, index: number): number
	local stop = index
	while stop <= #source and isSpaceOrTab(source, stop) do
		stop += 1
	end
	return stop
end

local function skipLineBreak(source: string, index: number): number
	local stop = index
	if string.byte(source, stop) == CARRIAGE_RETURN then
		stop += 1
	end
	if string.byte(source, stop) == LINE_FEED then
		stop += 1
	end
	return stop
end

local function mergeRangesSeparatedBySpaces(source: string, ranges: { Range }): { Range }
	local sorted = table.clone(ranges)
	table.sort(sorted, function(a: Range, b: Range)
		return a.start < b.start
	end)

	local merged: { Range } = {}
	for _, range in sorted do
		local last: Range? = merged[#merged]
		if last and (range.start <= last.stop or isOnlySpacesOrTabs(source, last.stop, range.start)) then
			last.stop = math.max(last.stop, range.stop)
		else
			table.insert(merged, { start = range.start, stop = range.stop })
		end
	end
	return merged
end

local function cutFor(source: string, range: Range, cursor: number): Cut
	local spaces_start = startOfSpacesBefore(source, range.start, cursor)
	local spaces_stop = endOfSpacesAfter(source, range.stop)

	local is_first_on_line = spaces_start == 1 or isLineBreak(source, spaces_start - 1)
	local is_last_on_line = spaces_stop > #source or isLineBreak(source, spaces_stop)
	local has_space_before = spaces_start < range.start
	local has_space_after = spaces_stop > range.stop

	if is_first_on_line and is_last_on_line then
		return { start = spaces_start, stop = skipLineBreak(source, spaces_stop), filler = "" }
	elseif is_last_on_line then
		return { start = spaces_start, stop = spaces_stop, filler = "" }
	elseif is_first_on_line or has_space_before then
		return { start = range.start, stop = spaces_stop, filler = "" }
	elseif has_space_after then
		return { start = range.start, stop = range.stop, filler = "" }
	else
		return { start = range.start, stop = range.stop, filler = " " }
	end
end

local function removeRanges(source: string, ranges: { Range }): string
	local parts: { string } = {}
	local cursor = 1

	for _, range in mergeRangesSeparatedBySpaces(source, ranges) do
		local cut = cutFor(source, range, cursor)
		table.insert(parts, string.sub(source, cursor, cut.start - 1))
		table.insert(parts, cut.filler)
		cursor = cut.stop
	end
	table.insert(parts, string.sub(source, cursor))

	return table.concat(parts)
end

local function rangeOf(parseresult: Syntax.CstParseResult, location: Syntax.Span): Range
	local line_offsets = parseresult.lineOffsets
	return {
		start = line_offsets[location.beginLine] + location.beginColumn - 1,
		stop = line_offsets[location.endLine] + location.endColumn - 1,
	}
end

local function allTokens(parseresult: Syntax.CstParseResult): { Syntax.CstToken }
	local tokens: { Syntax.CstToken } = Query.findAllFromRoot(parseresult, Utils.isToken).nodes
	table.insert(tokens, parseresult.eof)
	return tokens
end

local function isDirective(trivia: Syntax.Trivia): boolean
	return trivia.tag == "comment" and string.sub(trivia.text, 1, 3) == "--!"
end

local function shouldRemove(trivia: Syntax.Trivia, options: Options): boolean
	if trivia.tag == "whitespace" then
		return false
	end
	if options.keep_directives and isDirective(trivia) then
		return false
	end
	return true
end

local transformer: Transform.Migration = {
	options = {
		{
			kind = "boolean",
			name = "keep_directives",
			default = true,
		},
		{
			kind = "boolean",
			name = "keep_attributes",
			default = true,
		},
	},
	transform = function(context: Transform.Context<Options>)
		local parseresult = context.parseresult
		local options = context.options
		local ranges: { Range } = {}

		for _, token in allTokens(parseresult) do
			for _, trivia_list in { token.leadingTrivia, token.trailingTrivia } do
				for _, trivia in trivia_list do
					if shouldRemove(trivia, options) then
						table.insert(ranges, rangeOf(parseresult, trivia.location))
					end
				end
			end
		end

		if not options.keep_attributes then
			Query.findAllFromRoot(parseresult, Utils.isAttribute):forEach(function(attribute: Syntax.CstAttribute)
				table.insert(ranges, rangeOf(parseresult, attribute.location))
			end)
		end

		return removeRanges(context.source, ranges)
	end,
}

return transformer
