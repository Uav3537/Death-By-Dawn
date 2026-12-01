--!nocheck
-- Restructures the place so every asset lives under
-- ReplicatedStorage.Assets/{Sounds, Models, Animations}.
--
-- Run with: tilua-sync run tools/restructure-assets.luau -- dry   (report only)
--           tilua-sync run tools/restructure-assets.luau -- apply (do it)
--
-- What it does (apply):
--   1. Moves loose models / sounds / effects into Assets.
--   2. Replaces ability / footstep RemoteEvents inside character models with
--      BoolValue markers (the code now talks through @tilua-types/bridge).
--   3. Pulls every Sound and Animation out of character models into
--      Assets.Sounds.Characters.<AssetKey>/... and
--      Assets.Animations.Characters.<AssetKey>/..., tagging the model with an
--      "AssetKey" attribute. The server's CharacterAssets module clones them
--      back into the same place when the model spawns.
--   4. Removes the old Luau scripts, remotes and modules that src/ replaces.
--
-- Sounds/Animations inside scripts (e.g. the stock Animate script's children)
-- and KeyframeSequences (animation editor saves) are left where they are.

local mode = (...) or "dry"
local apply = mode == "apply"

local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local log = {}
local function note(fmt, ...)
	table.insert(log, string.format(fmt, ...))
end

local function path(inst)
	return inst:GetFullName()
end

local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if f then
		return f
	end
	if not apply then
		-- Dry run: return a detached stand-in so paths can still be reported.
		f = Instance.new("Folder")
		f.Name = name
		return f
	end
	f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function move(inst, newParent, label)
	if not inst then
		return
	end
	note("MOVE %s -> %s%s", path(inst), path(newParent), label and (" (" .. label .. ")") or "")
	if apply then
		inst.Parent = newParent
	end
end

local function destroy(inst, why)
	if not inst then
		return
	end
	note("DELETE %s%s", path(inst), why and (" (" .. why .. ")") or "")
	if apply then
		inst:Destroy()
	end
end

local function child(parent, ...)
	local cur = parent
	for _, name in { ... } do
		if not cur then
			return nil
		end
		cur = cur:FindFirstChild(name)
	end
	return cur
end

local Assets = RS:FindFirstChild("Assets") or (apply and (function()
	local f = Instance.new("Folder")
	f.Name = "Assets"
	f.Parent = RS
	return f
end)())

local Sounds = ensureFolder(Assets, "Sounds")
local Models = ensureFolder(Assets, "Models")
local Animations = ensureFolder(Assets, "Animations")

--==========================================================
-- 1. Whole-item moves
--==========================================================

local ModelChars = workspace:FindFirstChild("Characters")
if ModelChars then
	move(ModelChars, Models, "character templates")
end

move(Assets:FindFirstChild("Maps"), Models)
move(Assets:FindFirstChild("KillerCutscenes"), Models)

local Rigs = ensureFolder(Models, "Rigs")
for _, name in { "RetroJason", "Krystal", "Ao Oni", "Rig", "Voorhees", "ms4kill", "Every old jason milestone" } do
	move(workspace:FindFirstChild(name), Rigs)
end

local Templates = ensureFolder(Models, "Templates")
move(child(RS, "Folder", "Krystal"), Templates)
move(RS:FindFirstChild("AOONI"), Templates)
move(RS:FindFirstChild("StarterCharacter"), Templates)
move(RS:FindFirstChild("Rig"), Templates)

for _, name in { "Folder", "voorhees" } do
	local f = RS:FindFirstChild(name)
	if f and f:IsA("Folder") then
		local remaining = 0
		for _, c in f:GetChildren() do
			-- In a dry run the moved Krystal is still here.
			if apply or c.Name ~= "Krystal" then
				remaining += 1
			end
		end
		if remaining == 0 then
			destroy(f, "empty after move")
		else
			note("KEEP %s (not empty: %d)", path(f), remaining)
		end
	end
end

-- Loose sounds in Workspace (not playing) -> Sounds.Music
local Music = ensureFolder(Sounds, "Music")
for _, s in workspace:GetChildren() do
	if s:IsA("Sound") then
		move(s, Music)
	end
end

-- The unnamed folder in Assets: sounds -> Sounds.Misc, the rest -> Models.Misc
local unnamed = Assets:FindFirstChild("")
if unnamed then
	local SoundsMisc = ensureFolder(Sounds, "Misc")
	local ModelsMisc = ensureFolder(Models, "Misc")
	for _, c in unnamed:GetChildren() do
		if c:IsA("Sound") then
			move(c, SoundsMisc)
		else
			move(c, ModelsMisc)
		end
	end
	destroy(unnamed, "emptied")
end

-- Replicated state is not an asset
move(Assets:FindFirstChild("Values"), RS, "replicated state, not an asset")

-- Assets that lived inside scripts
local Abilities = child(SSS, "Scripts", "Players", "Abilities", "KillerAbilities")
local function enabledScript(parent, name)
	if not parent then
		return nil
	end
	for _, c in parent:GetChildren() do
		if c.Name == name and c:IsA("BaseScript") and c.Enabled then
			return c
		end
	end
	return nil
end
local function moveScriptSounds(scriptInst, dest)
	if not scriptInst then
		return
	end
	for _, c in scriptInst:GetChildren() do
		if c:IsA("Sound") then
			move(c, dest)
		end
	end
end
if Abilities then
	local AbilitySounds = ensureFolder(Sounds, "Abilities")
	moveScriptSounds(enabledScript(Abilities:FindFirstChild("Voorhees"), "Slash"),
		ensureFolder(ensureFolder(AbilitySounds, "Voorhees"), "Slash"))
	moveScriptSounds(enabledScript(Abilities:FindFirstChild("Aooni"), "Attack"),
		ensureFolder(ensureFolder(AbilitySounds, "Aooni"), "Attack"))
	moveScriptSounds(enabledScript(Abilities:FindFirstChild("SheetMusicBoss"), "Punch"),
		ensureFolder(ensureFolder(AbilitySounds, "SheetMusicBoss"), "Punch"))
end

local Preloads = child(SSS, "Scripts", "Players", "Preloads")
if Preloads then
	moveScriptSounds(Preloads:FindFirstChild("Ragdoll"), ensureFolder(Sounds, "Ragdoll"))
	moveScriptSounds(child(Preloads, "ChatService", "TalkHandler"), ensureFolder(Sounds, "Chat"))
end

local StatusScripts = child(SSS, "Scripts", "Players", "StatusEffects", "StatusHandler", "StatusEffects")
if StatusScripts then
	local Effects = ensureFolder(ensureFolder(Models, "Effects"), "StatusEffects")
	for _, name in { "Fire", "Bleeding" } do
		local s = StatusScripts:FindFirstChild(name)
		if s then
			local dest = ensureFolder(Effects, name)
			for _, c in s:GetChildren() do
				if c:IsA("ParticleEmitter") then
					move(c, dest)
				end
			end
		end
	end
end

--==========================================================
-- 2. RemoteEvent markers -> BoolValue markers
--==========================================================

local markerRoots = { Models, workspace, StarterPlayer }
-- In a dry run the moved items are still in their old places.
if not apply then
	table.insert(markerRoots, RS)
end

local function toMarker(remote)
	note("MARKER %s RemoteEvent -> BoolValue", path(remote))
	if not apply then
		return
	end
	local marker = Instance.new("BoolValue")
	marker.Name = remote.Name
	marker.Value = true
	for k, v in remote:GetAttributes() do
		marker:SetAttribute(k, v)
	end
	marker.Parent = remote.Parent
	remote:Destroy()
end

local seen = {}
for _, root in markerRoots do
	for _, d in root:GetDescendants() do
		if not seen[d] and d:IsA("RemoteEvent") then
			seen[d] = true
			local p = d.Parent
			if (p and p.Name == "Abilities") or d.Name == "StepEvent" then
				toMarker(d)
			end
		end
	end
end

--==========================================================
-- 3. Pull Sounds / Animations out of models
--==========================================================

local extractRoots = { Models, child(workspace, "Players"), StarterPlayer:FindFirstChild("StarterCharacter") }
if not apply then
	-- Dry run: the moves above did not happen, so look where things still are.
	table.insert(extractRoots, workspace)
	table.insert(extractRoots, RS)
end

local function insideScript(inst, stopAt)
	local p = inst.Parent
	while p and p ~= stopAt and p ~= game do
		if p:IsA("LuaSourceContainer") then
			return true
		end
		p = p.Parent
	end
	return false
end

local function ownerModel(inst)
	local p = inst.Parent
	while p and p ~= game do
		if p:IsA("Model") and p ~= workspace then
			return p
		end
		p = p.Parent
	end
	return nil
end

local function relPath(from, to)
	-- Names from `from` (exclusive) down to `to` (inclusive)
	local names = {}
	local cur = to
	while cur and cur ~= from do
		table.insert(names, 1, cur)
		cur = cur.Parent
	end
	return names
end

local function hasSameNamedSibling(inst)
	local p = inst.Parent
	if not p then
		return false
	end
	local count = 0
	for _, c in p:GetChildren() do
		if c.Name == inst.Name then
			count += 1
		end
	end
	return count > 1
end

local function attrString(inst)
	local keys = {}
	for k, v in inst:GetAttributes() do
		table.insert(keys, k .. "=" .. tostring(v))
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

local function signatureOf(inst)
	local parts = { inst.ClassName, inst.Name, attrString(inst) }
	if inst:IsA("Sound") then
		for _, prop in {
			"SoundId", "Volume", "Looped", "PlaybackSpeed", "TimePosition", "RollOffMode",
			"RollOffMinDistance", "RollOffMaxDistance", "PlayOnRemove", "Playing", "SoundGroup",
			"PlaybackRegionsEnabled", "PlaybackRegion", "LoopRegion",
		} do
			local ok, v = pcall(function()
				return inst[prop]
			end)
			table.insert(parts, prop .. "=" .. (ok and tostring(v) or "?"))
		end
	elseif inst:IsA("Animation") then
		table.insert(parts, inst.AnimationId)
	end
	for _, d in inst:GetDescendants() do
		table.insert(parts, "+" .. d.ClassName .. ":" .. d.Name .. ":" .. attrString(d))
	end
	return table.concat(parts, "|")
end

-- Collect what each owner holds
local owners = {} -- model -> { items = { {inst, kind, rel} }, sig }
local order = {}
local loose = {}
local problems = {}

local visited = {}
for _, root in extractRoots do
	if root then
		for _, d in root:GetDescendants() do
			if not visited[d] and (d:IsA("Sound") or d:IsA("Animation")) then
				visited[d] = true
				-- Skip sounds/animations nested in another sound/animation (they move with it)
				local p = d.Parent
				local nested = false
				while p and p ~= game do
					if p:IsA("Sound") or p:IsA("Animation") then
						nested = true
						break
					end
					p = p.Parent
				end
				if not nested and not insideScript(d, game) then
					local owner = ownerModel(d)
					-- Skip what step 1 just put in Sounds.* (Music, Misc, Abilities, ...)
					if d:IsDescendantOf(Sounds) or d:IsDescendantOf(Animations) then
						-- already an asset
					elseif not owner then
						table.insert(loose, d)
					else
						if not owners[owner] then
							owners[owner] = { items = {} }
							table.insert(order, owner)
						end
						local rel = relPath(owner, d.Parent)
						for _, seg in rel do
							if hasSameNamedSibling(seg) then
								table.insert(problems, string.format("ambiguous path segment %s for %s", path(seg), path(d)))
							end
						end
						local names = {}
						for _, seg in rel do
							table.insert(names, seg.Name)
						end
						table.insert(owners[owner].items, {
							inst = d,
							kind = d:IsA("Sound") and "Sounds" or "Animations",
							names = names,
						})
					end
				end
			end
		end
	end
end

for _, owner in order do
	local entry = owners[owner]
	local sigs = {}
	for _, item in entry.items do
		table.insert(sigs, table.concat(item.names, "/") .. "/" .. signatureOf(item.inst))
	end
	table.sort(sigs)
	entry.sig = table.concat(sigs, "\n")
end

-- Assign keys: owner name, deduplicated by identical content
local keySig = {}
-- Keys already present (from an earlier run) keep their content
for _, kind in { Sounds, Animations } do
	local chars = kind:FindFirstChild("Characters")
	if chars then
		for _, f in chars:GetChildren() do
			keySig[f.Name] = keySig[f.Name] or "<existing>"
		end
	end
end

local function sanitize(name)
	return (name:gsub("[%.%[%]\"]", "_"))
end

for _, owner in order do
	local entry = owners[owner]
	local existing = owner:GetAttribute("AssetKey")
	if existing then
		entry.key = existing
		entry.reuse = keySig[existing] == entry.sig
	else
		local candidates = { sanitize(owner.Name) }
		if owner.Parent then
			table.insert(candidates, sanitize(owner.Parent.Name .. "_" .. owner.Name))
		end
		local chosen, reuse
		for _, c in candidates do
			if keySig[c] == nil then
				chosen = c
				break
			elseif keySig[c] == entry.sig then
				chosen, reuse = c, true
				break
			end
		end
		if not chosen then
			local base = candidates[#candidates]
			local n = 2
			while true do
				local c = base .. "_" .. n
				if keySig[c] == nil then
					chosen = c
					break
				elseif keySig[c] == entry.sig then
					chosen, reuse = c, true
					break
				end
				n += 1
			end
		end
		entry.key = chosen
		entry.reuse = reuse
		keySig[chosen] = keySig[chosen] or entry.sig
	end
end

for _, p in problems do
	note("PROBLEM %s", p)
end

if #problems > 0 and apply then
	return "Aborted before step 3: ambiguous paths.\n" .. table.concat(log, "\n")
end

local CharSounds = ensureFolder(Sounds, "Characters")
local CharAnims = ensureFolder(Animations, "Characters")

for _, owner in order do
	local entry = owners[owner]
	note("OWNER %s -> AssetKey=%s%s (%d items)", path(owner), entry.key, entry.reuse and " [shared, identical]" or "", #entry.items)
	if apply then
		owner:SetAttribute("AssetKey", entry.key)
	end
	for _, item in entry.items do
		local base = item.kind == "Sounds" and CharSounds or CharAnims
		local dest = ensureFolder(base, entry.key)
		for _, n in item.names do
			dest = ensureFolder(dest, n)
		end
		if entry.reuse then
			if apply then
				item.inst:Destroy()
			end
		else
			if apply then
				item.inst.Parent = dest
			end
		end
	end
end

-- Sounds/Animations not in any model (e.g. cutscene SFX folders): mirror their path
for _, d in loose do
	local base = d:IsA("Sound") and Sounds or Animations
	if d:IsDescendantOf(Models) then
		local dest = base
		for _, seg in relPath(Models, d.Parent) do
			dest = ensureFolder(dest, seg.Name)
		end
		move(d, dest, "loose")
	else
		note("LOOSE-SKIP %s (outside Assets.Models)", path(d))
	end
end

--==========================================================
-- 4. Remove what src/ replaces
--==========================================================

destroy(SSS:FindFirstChild("Scripts"), "replaced by src/server")
destroy(child(StarterPlayer, "StarterPlayerScripts", "Clients"), "replaced by src/client (incl. the Protocol backdoor)")
destroy(Assets:FindFirstChild("Modules"), "replaced by src/shared/Data")
destroy(Assets:FindFirstChild("Events"), "replaced by bridge")

return (apply and "APPLIED\n" or "DRY RUN\n") .. table.concat(log, "\n")
