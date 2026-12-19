-- A small signal (event) for module-to-module messages on one side of the network: Connect, Once, Fire,
-- Wait. Handlers run in order, each in its own thread, so one that errors or yields can't stop the others.
local Signal = {}
Signal.__index = Signal

export type Connection = { Connected: boolean, Disconnect: (self: Connection) -> () }
export type Signal = {
	Connect: (self: Signal, handler: (...any) -> ()) -> Connection,
	Once: (self: Signal, handler: (...any) -> ()) -> Connection,
	Fire: (self: Signal, ...any) -> (),
	Wait: (self: Signal) -> ...any,
}

local Connection = {}
Connection.__index = Connection

function Connection:Disconnect()
	self.Connected = false
end

function Signal.new(): Signal
	return setmetatable({ _handlers = {} :: { any } }, Signal) :: any
end

function Signal:Connect(handler: (...any) -> ()): Connection
	local connection = setmetatable({ Connected = true, _handler = handler }, Connection)
	table.insert(self._handlers, connection)
	return connection :: any
end

function Signal:Once(handler: (...any) -> ()): Connection
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

function Signal:Fire(...: any)
	local alive = {}
	for _, connection in self._handlers do
		if connection.Connected then
			table.insert(alive, connection)
			task.spawn(connection._handler, ...)
		end
	end
	self._handlers = alive
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

return Signal
