-- A helmet flashlight for heroes (players and bots): a spotlight just in front of the face, so late
-- night waves stay playable. The owner's client turns on shadows for their own light.
local Flashlight = {}

function Flashlight.attach(character: Model)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) or head:FindFirstChild("Flashlight") then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "Flashlight"
	attachment.Position = Vector3.new(0.25, 0.1, -head.Size.Z / 2 - 0.25)
	attachment.Parent = head
	local light = Instance.new("SpotLight")
	light.Name = "Beam"
	light.Face = Enum.NormalId.Front
	light.Angle = 55
	light.Range = 60
	light.Brightness = 2.6
	light.Color = Color3.fromRGB(255, 240, 215)
	light.Shadows = false
	light.Parent = attachment
	local glow = Instance.new("PointLight")
	glow.Name = "Spill"
	glow.Range = 9
	glow.Brightness = 0.6
	glow.Color = Color3.fromRGB(255, 235, 210)
	glow.Parent = attachment
end

return Flashlight
