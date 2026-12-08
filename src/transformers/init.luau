local Transform = require("@transform")

local transformers: { [string]: Transform.Migration } = {
	remove_comments = require("@self/remove_comments"),
	remove_types = require("@self/remove_types"),
	rename_variables = require("@self/rename_variables"),
	trim_spaces = require("@self/trim_spaces"),
}

return table.freeze(transformers)
