--!nocheck
-- Read-only check: clones every model tagged with AssetKey, mounts it with the
-- server's CharacterAssets module, and reports how many Sounds / Animations
-- came back. Nothing is parented into the place; the clones are destroyed.
--
-- tilua-sync run tools/check-mount.luau

local CharacterAssets = require(game.ServerScriptService.Server.Assets.CharacterAssets)

local function count(root)
	local sounds, anims = 0, 0
	for _, d in root:GetDescendants() do
		local p = d.Parent
		local inScript = false
		while p and p ~= root do
			if p:IsA("LuaSourceContainer") then
				inScript = true
				break
			end
			p = p.Parent
		end
		if not inScript then
			if d:IsA("Sound") then
				sounds += 1
			elseif d:IsA("Animation") then
				anims += 1
			end
		end
	end
	return sounds, anims
end

local out = {}
for _, root in { game.ReplicatedStorage.Assets.Models, workspace.Players, game.StarterPlayer } do
	for _, d in root:GetDescendants() do
		if d:GetAttribute("AssetKey") ~= nil and d:IsA("Model") then
			local beforeS, beforeA = count(d)
			local clone = d:Clone()
			CharacterAssets.mount(clone)
			local afterS, afterA = count(clone)
			table.insert(out, string.format("%-70s key=%-28s sounds %d->%d anims %d->%d",
				d:GetFullName(), tostring(d:GetAttribute("AssetKey")), beforeS, afterS, beforeA, afterA))
			clone:Destroy()
		end
	end
end
return table.concat(out, "\n")
