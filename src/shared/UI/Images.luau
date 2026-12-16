-- Uploaded UI images (portraits and icons rendered in Blender, ids in Generated/AssetIds.Images) and
-- player headshots. Everything here returns nil when an image isn't available, so callers fall back to
-- text.
local Players = game:GetService("Players")

local AssetIds = require(script.Parent.Parent.Generated.AssetIds) :: any

local Images = {}

-- "rbxassetid://…" for an uploaded image such as "Portrait_Vanguard" or "Icon_Commando_Q", or nil.
function Images.get(name: string): string?
	local images = AssetIds.Images
	local id = images and images[name]
	if typeof(id) == "number" and id > 0 then
		return "rbxassetid://" .. tostring(id)
	end
	return nil
end

local headshots: { [number]: string } = {}
local pending: { [number]: boolean } = {}

-- The player's headshot if it has been fetched; starts fetching it otherwise.
function Images.headshot(userId: number): string?
	if userId <= 0 then
		return nil
	end
	local cached = headshots[userId]
	if cached then
		return cached
	end
	if not pending[userId] then
		pending[userId] = true
		task.spawn(function()
			local ok, content = pcall(function()
				return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and typeof(content) == "string" then
				headshots[userId] = content
			end
		end)
	end
	return nil
end

return Images
