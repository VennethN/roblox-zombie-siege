-- What the world builder hands to the rest of the server (World.build / World.get, docs/CONTRACT.md,
-- "World"). Types only. Every instance named here exists after World.build(); slots for upgrades a player
-- hasn't bought yet exist too (Plots hides and shows them).
local Handles = {}

-- An oriented box region (fishing water, hunting ground).
export type Box = { CFrame: CFrame, Size: Vector3 }

-- A stretch of water you can fish: casts must land inside Region (its top is the water surface).
export type FishingSpot = {
	Id: string, -- unique, e.g. "Lake1"
	Zone: string, -- Config.Zones.Fishing id: "Lake", "River" or "Sea"
	Region: Box,
	Surface: number, -- the water's surface height (Y)
}

-- Where animals of a hunting zone roam: they stay inside Region and spawn at Spawns (ground points).
export type HuntingArea = {
	Zone: string, -- Config.Zones.Hunting id: "Pines", "Reeds" or "Highlands"
	Region: Box,
	Spawns: { Vector3 },
}

-- A place a forage node can grow. Kinds lists the Config.Zones.ForageNodes kinds that suit the spot.
export type ForageSpot = {
	Zone: string, -- Config.Zones.Forage id: "Pines", "Cove" or "Highlands"
	Position: Vector3, -- on the ground
	Normal: Vector3,
	Kinds: { string },
}

export type StationSlot = {
	Id: string, -- Config.Stations id
	Model: Model,
	Part: BasePart, -- the work surface: prompts go here; the cook stands within 8 studs of it
}

export type TableSlot = {
	Index: number,
	Model: Model,
	Top: BasePart, -- the table top (the serve prompt goes here; the plate is placed on it)
	Chair: BasePart, -- the guest's chair
	SitCFrame: CFrame, -- where a seated guest's HumanoidRootPart goes (facing the table)
	Stand: Vector3, -- the floor point beside the chair a guest walks to before sitting
}

export type BedSlot = {
	Index: number,
	Model: Model,
	Soil: BasePart, -- the bed's soil (prompts go here; crops are drawn on top of it)
}

export type DecorSlot = { Id: string, Model: Model }

export type PlotHandles = {
	Index: number, -- 1..Economy.MaxPlots
	Model: Model,
	Origin: CFrame, -- the plot's centre on the ground, LookVector towards the street
	Door: BasePart, -- the front door (inside face): guests walk through it
	Entrance: Vector3, -- the floor point just inside the door
	Sign: BasePart, -- the OPEN/CLOSED board by the door (prompt parent; a SurfaceGui shows the state)
	Nameplate: BasePart, -- the board above the door (a SurfaceGui shows the restaurant's name)
	Pass: BasePart, -- the counter between kitchen and dining room where plated dishes can wait
	Stations: { [string]: StationSlot }, -- every Config.Stations id
	Tables: { TableSlot }, -- Config.Upgrades.Tables.Max slots
	Beds: { BedSlot }, -- Config.Upgrades.Beds.Max slots
	Decor: { [string]: DecorSlot }, -- every Config.Upgrades.Decor id
	Kitchen: Box, -- the kitchen floor area (cooks inside it may use the stations)
	Approach: { Vector3 }, -- floor points from the street to Entrance (guests walk these in order)
	Exit: { Vector3 }, -- floor points from Entrance back out to the street
	Home: CFrame, -- where the owner appears with the "Go to my restaurant" button
}

export type ShopCounter = { Id: string, Counter: BasePart } -- Config.Shops id

export type WorldHandles = {
	Root: Folder, -- workspace.World
	Spawn: CFrame, -- the plaza, where players arrive
	Plaza: Vector3,
	GuestSpawns: { Vector3 }, -- street ends where guests appear and leave
	Plots: { PlotHandles },
	Shops: { [string]: ShopCounter },
	Fishing: { FishingSpot },
	Hunting: { HuntingArea },
	Forage: { ForageSpot },
	Highlands: Box, -- the Highlands area (2-star zone): gathering there needs Zones.stars("Highlands")
}

return Handles
