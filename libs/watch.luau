local Fs = require("@std/fs")
local Path = require("@std/path")
local Task = require("@std/task")

export type ChangeKind = "created" | "removed" | "changed"
export type Change = {
	path: Path.Path,
	kind: ChangeKind,
}
export type OnChanges = (changes: { Change }) -> ()

type Snapshot = { [string]: Fs.FileMetadata }

local POLL_INTERVAL = 0.1

local Watch = {}

local function tryReadMetadata(path: Path.Path): Fs.FileMetadata?
	local success, metadata = pcall(Fs.metadata, path)
	return if success then metadata else nil
end

local function createSnapshot(root: Path.Path): Snapshot
	local snapshot: Snapshot = {}
	local walker = Fs.walk(root, { recursive = true })

	local path = walker()
	while path do
		local metadata = tryReadMetadata(path)
		if metadata then
			snapshot[Path.format(path)] = metadata
		end
		path = walker()
	end

	return snapshot
end

local function isModified(previous: Fs.FileMetadata, current: Fs.FileMetadata): boolean
	if previous.type ~= current.type then
		return true
	end
	if current.type == "dir" then
		return false
	end
	return previous.size ~= current.size or previous.modified:toNanoseconds() ~= current.modified:toNanoseconds()
end

local function newChange(path: string, kind: ChangeKind): Change
	return {
		path = Path.resolve(path),
		kind = kind,
	}
end

local function compareSnapshots(previous: Snapshot, current: Snapshot): { Change }
	local changes: { Change } = {}

	for path in previous do
		if not current[path] then
			table.insert(changes, newChange(path, "removed"))
		end
	end

	for path, metadata in current do
		local previous_metadata = previous[path]
		if not previous_metadata then
			table.insert(changes, newChange(path, "created"))
		elseif isModified(previous_metadata, metadata) then
			table.insert(changes, newChange(path, "changed"))
		end
	end

	return changes
end

function Watch.watch(root: Path.Path, onChanges: OnChanges): never
	local previous = createSnapshot(root)

	while true do
		Task.wait(POLL_INTERVAL)

		local current = createSnapshot(root)
		local changes = compareSnapshots(previous, current)
		previous = current

		if #changes > 0 then
			onChanges(changes)
		end
	end
end

return Watch
