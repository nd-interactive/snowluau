local Fs = require("@std/fs")
local Json = require("@std/json")

local Sourcemap = {}

local SOURCEMAP_NAME = "sourcemap.json"

export type Sourcemap = {
	name: string,
	className: string,
	filePaths: { string }?,
	children: { Sourcemap }?,
}

function Sourcemap.read(): Sourcemap
	if not Fs.exists(SOURCEMAP_NAME) then
		error(`{SOURCEMAP_NAME}: file not found in the current directory`, 0)
	end

	return Json.deserialize(Fs.readFileToString(SOURCEMAP_NAME)) :: Sourcemap
end

return Sourcemap
