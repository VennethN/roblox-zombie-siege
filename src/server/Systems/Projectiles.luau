-- Server-simulated projectiles: anchored visuals moved every frame, with sphere casts for collisions.
local RunService = game:GetService("RunService")

export type Spec = {
	Origin: Vector3,
	Velocity: Vector3,
	Gravity: number?,
	Radius: number?,
	MaxTime: number,
	Visual: Model?,
	SpinAxis: Vector3?,
	SpinSpeed: number?,
	Params: RaycastParams,
	-- Called every step with the previous and new positions; return true to stop the projectile.
	OnStep: ((from: Vector3, to: Vector3) -> boolean?)?,
	-- Called once when it stops (hit = nil when it timed out or OnStep stopped it).
	OnEnd: ((position: Vector3, hit: RaycastResult?) -> ())?,
}

local Projectiles = {}

type Active = { Spec: Spec, Position: Vector3, Velocity: Vector3, Age: number, Spin: number }
local active: { Active } = {}

local function finish(p: Active, hit: RaycastResult?)
	local visual = p.Spec.Visual
	if visual then
		visual:Destroy()
	end
	if p.Spec.OnEnd then
		task.spawn(p.Spec.OnEnd, if hit then hit.Position else p.Position, hit)
	end
end

function Projectiles.launch(spec: Spec)
	local p: Active = { Spec = spec, Position = spec.Origin, Velocity = spec.Velocity, Age = 0, Spin = 0 }
	if spec.Visual then
		for _, part in spec.Visual:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
		spec.Visual:PivotTo(CFrame.new(spec.Origin))
		spec.Visual.Parent = workspace:FindFirstChild("Projectiles") or workspace
	end
	table.insert(active, p)
end

RunService.Heartbeat:Connect(function(dt)
	for i = #active, 1, -1 do
		local p = active[i]
		local spec = p.Spec
		p.Age += dt
		local gravity = spec.Gravity or 0
		local velocity = p.Velocity - Vector3.new(0, gravity * dt, 0)
		local from = p.Position
		local delta = (p.Velocity + velocity) * 0.5 * dt
		p.Velocity = velocity
		local hit: RaycastResult?
		if delta.Magnitude > 0 then
			if spec.Radius and spec.Radius > 0 then
				hit = workspace:Spherecast(from, spec.Radius, delta, spec.Params)
			else
				hit = workspace:Raycast(from, delta, spec.Params)
			end
		end
		local to = if hit then hit.Position else from + delta
		p.Position = to
		local stop = false
		if spec.OnStep then
			stop = spec.OnStep(from, to) == true
		end
		if spec.Visual then
			p.Spin += (spec.SpinSpeed or 0) * dt
			local axis = spec.SpinAxis or Vector3.xAxis
			local look = if velocity.Magnitude > 0.1 then CFrame.lookAt(to, to + velocity) else CFrame.new(to)
			spec.Visual:PivotTo(look * CFrame.fromAxisAngle(axis, p.Spin))
		end
		if hit or stop or p.Age >= spec.MaxTime then
			table.remove(active, i)
			finish(p, hit)
		end
	end
end)

return Projectiles
