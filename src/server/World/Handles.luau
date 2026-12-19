-- What the world builder hands to the rest of the server (World.build / World.get, docs/CONTRACT.md,
-- "World"). Types only. Every instance named here exists after World.build(); slots for upgrades a player
-- hasn't bought yet exist too (Plots hides and shows them by reparenting their models).
--
-- Every diner is the Model workspace.World.Diners["Diner" .. index]. The client finds its own through the
-- player's "Plot" attribute, and the station camera views through the Folder "Cameras" in it: one
-- invisible, non-colliding Part per station id (Register, Grill, Fryer, Build, Drinks) whose CFrame is the
-- camera's view of that station.
local Handles = {}

export type Box = { CFrame: CFrame, Size: Vector3 }

-- Common to every station: where the cook stands to work it (feet on the floor, facing the station), the
-- camera view (also the Cameras part), and the station's model (prompts go on Model.PrimaryPart).
export type StationBase = { Model: Model, Stand: CFrame, Camera: CFrame }

export type RegisterHandles = StationBase & {
	Register: BasePart, -- the till on the counter
	Customer: CFrame, -- where the ordering customer stands (feet on the floor, facing the counter)
}

export type GrillHandles = StationBase & {
	Slots: { CFrame }, -- Stations.Grill.Slots.Max patty spots on the grill top (Y = the top surface)
	Bins: { [string]: BasePart }, -- the raw-patty cooler: one bin per patty kind (Menu patties)
	Shaker: BasePart, -- the seasoning shaker
	Tray: { CFrame }, -- Stations.Grill.TraySlots spots on the warming tray (between the grill and the build board)
	Lamp: Model, -- the heat lamp over the tray (an upgrade slot)
	Spatula: CFrame, -- where the spatula rests (for an idle animation; optional use)
}

export type BasketHandles = { Model: Model, Up: CFrame, Down: CFrame } -- the basket hanging, and in the oil

export type FryerHandles = StationBase & {
	Baskets: { BasketHandles }, -- Stations.Fryer.Baskets.Max (the third is an upgrade slot)
	Bags: { [string]: BasePart }, -- frozen bags, one per fries kind (Menu fries)
	Hopper: CFrame, -- the draining tray where cooked fries are tipped
	Salt: BasePart, -- the salt shaker
	Cartons: { [string]: BasePart }, -- "S", "M", "L" carton stacks
	Fill: CFrame, -- where a carton stands while being filled
}

export type BuildHandles = StationBase & {
	Board: CFrame, -- the bottom bun's centre on the board; the arm swings along Board.RightVector
	Buns: { [string]: BasePart }, -- one bin per bun (Menu buns)
	Bins: { [string]: BasePart }, -- one bin per cheese and topping (Menu cheeses and toppings)
	Sauces: { [string]: BasePart }, -- one bottle per sauce (Menu sauces)
	ArmHeight: number, -- height above Board where the drop arm holds a piece
	Trash: BasePart, -- the bin to throw a burger away
	Wrap: BasePart, -- the wrapping paper: finish the burger
}

export type NozzleHandles = { Part: BasePart, Spot: CFrame } -- the tap, and where a cup stands under it

export type DrinksHandles = StationBase & {
	Nozzles: { [string]: NozzleHandles }, -- one per drink flavour (Menu drinks)
	Cups: { [string]: BasePart }, -- "S", "M", "L" cup stacks
	Ice: BasePart, -- the ice lever
	Lids: BasePart, -- the lid stack
	Trash: BasePart,
}

export type SeatSlot = { Index: number, Model: Model, Seat: BasePart, SitCFrame: CFrame, Stand: Vector3 }
export type DecorSlot = { Id: string, Model: Model }

export type DinerHandles = {
	Index: number,
	Model: Model, -- workspace.World.Diners["Diner" .. Index]
	Origin: CFrame, -- the lot's centre on the ground, LookVector towards the street
	Stations: {
		Register: RegisterHandles,
		Grill: GrillHandles,
		Fryer: FryerHandles,
		Build: BuildHandles,
		Drinks: DrinksHandles,
	},
	Kitchen: Box, -- the kitchen floor behind the counter
	Pass: { CFrame }, -- 4 serve-tray spots on the counter (finished parts of an order gather on a tray)
	TicketRail: { CFrame }, -- 8 spots on the rail above the pass where printed tickets hang
	Queue: { CFrame }, -- spots in the order line, [1] at the register (feet on the floor, facing the counter)
	Seats: { SeatSlot }, -- 10 waiting seats in the lobby (seats beyond Upgrades.seats are upgrade slots)
	Pickup: CFrame, -- where a customer steps up to collect their tray (feet on the floor, facing the counter)
	Door: BasePart,
	Approach: { Vector3 }, -- floor points from the street to just inside the door
	Exit: { Vector3 }, -- floor points from just inside the door back out to the street
	Decor: { [string]: DecorSlot }, -- every Config.Upgrades id in the Decor and Lobby groups that changes the room
	Sign: BasePart, -- OPEN/CLOSED board by the door (prompt parent; a SurfaceGui named "SignGui")
	Nameplate: BasePart, -- above the door (a SurfaceGui "NameGui" with a TextLabel "Text")
	Home: CFrame, -- where the owner appears (feet on the floor, just inside the kitchen)
}

export type WorldHandles = {
	Root: Folder, -- workspace.World
	Spawn: CFrame, -- the street, where players arrive (feet on the ground)
	GuestSpawns: { Vector3 }, -- street ends where customers appear and leave
	Diners: { DinerHandles },
	ShopCounter: BasePart?, -- optional: a supply-store counter on the street that opens the upgrade shop
}

return Handles
