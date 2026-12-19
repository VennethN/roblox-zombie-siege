-- Goals shown at the side of the screen: the first ones teach a shift (take an order, cook, build, pour,
-- serve, close the day), the later ones point at the next steps. A goal is done when a stat counter reaches
-- Need; its reward is paid once. Systems count stats with Progression.bump(player, stat, by).
local Goals = {}

Goals.Stats = {
	"OrdersTaken", -- orders taken at the register
	"PattiesCooked", -- patties taken off the grill
	"PerfectPatties", -- patties scoring 95+
	"FriesCooked", -- cartons filled
	"BurgersBuilt", -- burgers wrapped
	"DrinksPoured", -- drinks lidded
	"Served", -- customers served
	"Excellent", -- customers scoring 90+
	"DaysClosed", -- days finished
	"CriticsPleased", -- critics scoring 80+
	"UpgradesBought",
	"Rank", -- set: the current rank
	"Earned", -- coins earned (tips and wages)
}

export type Goal = { Id: string, Text: string, Stat: string, Need: number, Reward: number }

Goals.List = {
	{ Id = "first_order", Text = "Take an order at the register", Stat = "OrdersTaken", Need = 1, Reward = 20 },
	{ Id = "first_patty", Text = "Cook a patty and take it off the grill", Stat = "PattiesCooked", Need = 1, Reward = 20 },
	{ Id = "first_burger", Text = "Build and wrap a burger", Stat = "BurgersBuilt", Need = 1, Reward = 20 },
	{ Id = "first_serve", Text = "Serve your first customer", Stat = "Served", Need = 1, Reward = 40 },
	{ Id = "first_day", Text = "Finish your first day", Stat = "DaysClosed", Need = 1, Reward = 60 },
	{ Id = "first_upgrade", Text = "Buy an upgrade", Stat = "UpgradesBought", Need = 1, Reward = 50 },
	{ Id = "perfect_patty", Text = "Cook a perfect patty (95+)", Stat = "PerfectPatties", Need = 1, Reward = 60 },
	{ Id = "excellent", Text = "Score 90+ with a customer", Stat = "Excellent", Need = 1, Reward = 80 },
	{ Id = "rank_three", Text = "Reach rank 3", Stat = "Rank", Need = 3, Reward = 120 },
	{ Id = "fifty_served", Text = "Serve 50 customers", Stat = "Served", Need = 50, Reward = 250 },
	{ Id = "critic", Text = "Please a food critic (80+)", Stat = "CriticsPleased", Need = 1, Reward = 300 },
	{ Id = "ten_days", Text = "Finish 10 days", Stat = "DaysClosed", Need = 10, Reward = 400 },
	{ Id = "rank_ten", Text = "Reach rank 10", Stat = "Rank", Need = 10, Reward = 1000 },
} :: { Goal }

Goals.Shown = 3

function Goals.get(id: string?): Goal?
	for _, goal in Goals.List do
		if goal.Id == id then
			return goal
		end
	end
	return nil
end

return Goals
