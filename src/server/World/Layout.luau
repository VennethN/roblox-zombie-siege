--!strict
-- Where things are on Maple Street (World/*). The street runs east-west along the X axis. The diners stand
-- side by side on its north side (+Z) with their glass fronts towards the road (their Origin looks along -Z);
-- the shops, with the Supply Co. in the middle, face them across the road. The sidewalks and diner floors are
-- at Y = 0, the road half a stud lower.
--
--   Z   80 ......... back alley fence, the town beyond
--       64 ......... back walls of the diners
--       16 ......... diner fronts (glass, doors)
--       10 ......... the walking line: customers walk along it (keep it clear)
--      4.6 ......... lamp posts, trees, benches (the furniture strip, between the walking line and the curb)
--        4 ......... north curb
--      -11 ......... centre line of the road
--      -26 ......... south curb
--      -38 ......... shop fronts
local Economy = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Economy"))

local Layout = {}

Layout.Count = Economy.MaxPlots -- diners on the street
Layout.Pitch = 66 -- studs between the middles of neighbouring diners (each is 60 wide: 6 between)
Layout.DinerZ = 40 -- the diners' middles (their lots are 48 deep: fronts at Z = 16, backs at 64)
Layout.Width = 60
Layout.Depth = 48

Layout.Walk = 10 -- the walking line on the north sidewalk (Z)
Layout.Curb = 4 -- north curb (Z); the sidewalk runs from here to the diner fronts
Layout.Furniture = { 4.6, 8.4 } -- the furniture strip on the north sidewalk (Z range)
Layout.RoadTop = -0.5 -- the road's surface (Y); sidewalks and floors are at 0
Layout.SouthCurb = -26
Layout.Shops = -38 -- the shop fronts on the south side (Z)
Layout.SouthFurniture = { -30.6, -26.6 }
Layout.End = 215 -- the main street runs from X = -End to End, between two cross streets
Layout.Cross = 30 -- cross streets' width

-- The street-level CFrame of diner `index`'s lot: its middle on the ground, looking towards the road.
function Layout.origin(index: number): CFrame
	local x = (index - (Layout.Count + 1) / 2) * Layout.Pitch
	return CFrame.new(x, 0, Layout.DinerZ)
end

return Layout
