local Transform = require("@transform")
local Syntax = require("@std/syntax")
local Types = require("@std/syntax/types")
local Query = require("@std/syntax/query")
local Utils = require("@std/syntax/utils")
local Printer = require("@std/syntax/printer")

type TypeAssertions = { Syntax.CstExprTypeAssertion }

local REMOVE: Types.Replacement = ""
local REMOVE_INCLUDING_TRIVIA: Types.Replacement = Utils.replacementWithoutTrivia("")

local function removeUnlessAlreadyReplaced(replacements: Types.Replacements, node: Syntax.CstNode)
	if replacements[node] == nil then
		replacements[node] = REMOVE
	end
end

local function removeFunctionTypes(replacements: Types.Replacements, func: Syntax.CstExprFunction)
	if func.returnSpecifier then
		replacements[func.returnSpecifier] = REMOVE
	end
	if func.returnAnnotation then
		replacements[func.returnAnnotation] = REMOVE
	end
	if func.varargColon then
		replacements[func.varargColon] = REMOVE
	end
	if func.varargAnnotation then
		replacements[func.varargAnnotation] = REMOVE
	end

	if func.openGenerics then
		replacements[func.openGenerics] = REMOVE_INCLUDING_TRIVIA
	end
	for index, generic in func.generics do
		replacements[generic.name] = REMOVE_INCLUDING_TRIVIA
		if generic.equals then
			replacements[generic.equals] = REMOVE_INCLUDING_TRIVIA
		end
		if generic.default then
			replacements[generic.default] = REMOVE_INCLUDING_TRIVIA
		end
		local separator = func.generics.separators[index]
		if separator then
			replacements[separator] = REMOVE_INCLUDING_TRIVIA
		end
	end
	for index, generic_pack in func.genericPacks do
		replacements[generic_pack.name] = REMOVE_INCLUDING_TRIVIA
		replacements[generic_pack.ellipsis] = REMOVE_INCLUDING_TRIVIA
		if generic_pack.equals then
			replacements[generic_pack.equals] = REMOVE_INCLUDING_TRIVIA
		end
		if generic_pack.default then
			replacements[generic_pack.default] = REMOVE_INCLUDING_TRIVIA
		end
		local separator = func.genericPacks.separators[index]
		if separator then
			replacements[separator] = REMOVE_INCLUDING_TRIVIA
		end
	end
	if func.closeGenerics then
		replacements[func.closeGenerics] = REMOVE
	end
end

local function removeInstantiation(replacements: Types.Replacements, instantiate: Syntax.CstExprInstantiate)
	replacements[instantiate.leftArrow1] = REMOVE_INCLUDING_TRIVIA
	replacements[instantiate.leftArrow2] = REMOVE_INCLUDING_TRIVIA
	replacements[instantiate.rightArrow1] = REMOVE_INCLUDING_TRIVIA
	replacements[instantiate.rightArrow2] = REMOVE
	for _, argument in instantiate.typeArguments do
		replacements[argument] = REMOVE_INCLUDING_TRIVIA
	end
	for _, separator in instantiate.typeArguments.separators do
		replacements[separator] = REMOVE_INCLUDING_TRIVIA
	end
end

local function isMultipleValueExpression(expression: Syntax.CstExpr): boolean
	return expression.tag == "call" or expression.tag == "vararg"
end

local function keepSingleValueWithParentheses(replacements: Types.Replacements, assertions: TypeAssertions)
	for index = #assertions, 1, -1 do
		local assertion = assertions[index]
		local operand = assertion.operand
		replacements[operand] = Utils.replacementWithoutTrivia("(" .. Printer.printNode(operand, replacements))
		replacements[assertion.operator] = ")"
	end
end

local function isTypeOnlyNode(node: Syntax.CstNode): boolean
	return Utils.isType(node) ~= nil
		or Utils.isTypePack(node) ~= nil
		or Utils.isStatTypeAlias(node) ~= nil
		or Utils.isStatTypeFunction(node) ~= nil
end

local transformer: Transform.Migration = {
	transform = function(context: Transform.Context)
		local replacements: Types.Replacements = {}
		local multiple_value_assertions: TypeAssertions = {}

		local function removeTypes(node: Syntax.CstNode)
			if isTypeOnlyNode(node) then
				removeUnlessAlreadyReplaced(replacements, node)
				return
			end

			local assertion = Utils.isExprTypeAssertion(node)
			if assertion then
				replacements[assertion.operator] = REMOVE
				if isMultipleValueExpression(assertion.operand) then
					table.insert(multiple_value_assertions, assertion)
				end
				return
			end

			local cst_local = Utils.isLocal(node)
			if cst_local then
				if cst_local.colon then
					replacements[cst_local.colon] = REMOVE
				end
				return
			end

			local func = Utils.isExprFunction(node)
			if func then
				removeFunctionTypes(replacements, func)
				return
			end

			local instantiate = Utils.isExprInstantiate(node)
			if instantiate then
				removeInstantiation(replacements, instantiate)
			end
		end

		Query.findAllFromRoot(context.parseresult, function(node: Syntax.CstNode)
			return node
		end):forEach(removeTypes)

		keepSingleValueWithParentheses(replacements, multiple_value_assertions)

		return Printer.printFile(context.parseresult, replacements)
	end,
}

return transformer
