-- Goals shown in the corner of the screen: the first ones teach the game (catch, forage, hunt, plant, open,
-- serve), the later ones point at the next steps. A goal is done when a stat counter reaches Need; its
-- reward is paid once. Systems count stats with Progression.bump(player, stat, by) (docs/CONTRACT.md).
local Goals = {}

-- Every stat counter the game keeps (Profile.Stats). "Stars" is set, not counted (the current star level).
Goals.Stats = {
	"Fished", -- fish landed (rod)
	"Hunted", -- animals caught (bow or snare)
	"Foraged", -- forage nodes picked
	"Planted", -- crops planted
	"Harvested", -- beds harvested
	"Cooked", -- dishes plated
	"Served", -- guests served
	"Perfect", -- 5-star dishes plated
	"CriticsPleased", -- critics served a 4- or 5-star dish
	"Opened", -- times the restaurant was opened
	"Earned", -- coins earned from guests
	"Stars", -- reputation stars (set)
}

export type Goal = { Id: string, Text: string, Stat: string, Need: number, Reward: number }

Goals.List = {
	{ Id = "first_fish", Text = "Catch a fish at Stillwater Lake or the pier", Stat = "Fished", Need = 1, Reward = 40 },
	{ Id = "first_forage", Text = "Forage 3 times in the pines or on the beach", Stat = "Foraged", Need = 3, Reward = 40 },
	{ Id = "first_plant", Text = "Plant a crop in your garden", Stat = "Planted", Need = 1, Reward = 30 },
	{ Id = "first_hunt", Text = "Catch a wild animal with your bow or a snare", Stat = "Hunted", Need = 1, Reward = 50 },
	{ Id = "open_doors", Text = "Open your restaurant", Stat = "Opened", Need = 1, Reward = 30 },
	{ Id = "first_serve", Text = "Serve your first guest", Stat = "Served", Need = 1, Reward = 60 },
	{ Id = "ten_served", Text = "Serve 10 guests", Stat = "Served", Need = 10, Reward = 150 },
	{ Id = "first_harvest", Text = "Harvest a garden bed", Stat = "Harvested", Need = 1, Reward = 40 },
	{ Id = "perfect_dish", Text = "Cook a 5-star dish", Stat = "Perfect", Need = 1, Reward = 120 },
	{ Id = "star_one", Text = "Earn your first reputation star", Stat = "Stars", Need = 1, Reward = 100 },
	{ Id = "critic", Text = "Impress a food critic", Stat = "CriticsPleased", Need = 1, Reward = 250 },
	{ Id = "fifty_served", Text = "Serve 50 guests", Stat = "Served", Need = 50, Reward = 400 },
	{ Id = "star_two", Text = "Reach two stars: the Highlands open", Stat = "Stars", Need = 2, Reward = 300 },
	{ Id = "star_three", Text = "Reach three stars", Stat = "Stars", Need = 3, Reward = 800 },
} :: { Goal }

-- How many unfinished goals the corner list shows at once.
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
