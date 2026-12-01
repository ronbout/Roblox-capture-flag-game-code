--!strict
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const RunService = game:GetService("RunService")
const NpcUtils = require(ServerScriptService.Modules.NpcUtils)

const GameInfo = ReplicatedStorage:WaitForChild("GameInfo")
const GameParameters = require(GameInfo.GameParameters)

local SimpleStateMachine = require(ReplicatedStorage.Shared.SimpleStateMachine)
local Idle = require(ReplicatedStorage.Shared["Guard Script"].States.Idle)
local WalkToRandomFlag = require(ReplicatedStorage.Shared["Guard Script"].States.WalkToRandomFlag)
local Attack = require(ReplicatedStorage.Shared["Guard Script"].States.Attack)
local Chase = require(ReplicatedStorage.Shared["Guard Script"].States.Chase)

-- Types.
type Context = SimpleStateMachine.Context
type StateMachine = SimpleStateMachine.StateMachine

-- Constants.
const CLOSE_TO_FLAG_DISTANCE = 7
const IDLE_DURATION = 1
const CHASE_RANGE = script.Parent:GetAttribute("DetectionDistance") :: number
const ATTACK_RANGE = 10

local character = script.Parent
local humanoid = script.Parent:FindFirstChildOfClass("Humanoid") :: Humanoid
local humanoidRootPart = script.Parent:WaitForChild("HumanoidRootPart")

local function isNearTargetFlag(context: Context): boolean
	local char = context.character :: Model
	local characterPosition = char:GetPivot().Position
	local flagPosition = context.targetFlag:GetPivot().Position :: Vector3
	-- need to equalize Y as the flag is taller than the person, but we don't care about that distance
	flagPosition = Vector3.new(flagPosition.X, characterPosition.Y, flagPosition.Z)
	local distance = (characterPosition - flagPosition).Magnitude
	return distance <= CLOSE_TO_FLAG_DISTANCE
end

local function isIdleTimerDone(context: Context): boolean
	return os.clock() - context.idleStartTime >= IDLE_DURATION
end

local function isAnyPlayerNearbyForChase(context: Context): boolean
	-- check nearby player with chase range and can see required.  No other tests needed.
	local nearbyPlayer, _distance =
		NpcUtils.getNearestPlayer(context.character, CHASE_RANGE, true, GameParameters.raycastDebug)
	if nearbyPlayer then
		context.targetPlayer = nearbyPlayer
		return true
	end
	return false
end

local function isAnyPlayerNearbyForAttack(context: Context): boolean
	-- check nearby player with attack range and can see required.  No other tests needed.
	local nearbyPlayer, _distance =
		NpcUtils.getNearestPlayer(context.character, ATTACK_RANGE, true, GameParameters.raycastDebug)
	if nearbyPlayer then
		context.targetPlayer = nearbyPlayer
		return true
	end
	return false
end

local function canAttackChasedPlayer(context: Context): boolean
	-- if can see player within Attack range.   If it can MoveTo the player
	local guard: Model = context.character
	local chasedPlayer: Player = context.targetPlayer
	local chasedChar: Model = chasedPlayer.Character
	local canSeeChasedPlayer =
		NpcUtils.canSeeCharacter(guard, chasedChar, ATTACK_RANGE, nil, GameParameters.raycastDebug)
	-- warn("can see chased player: ", canSeeChasedPlayer)
	if not canSeeChasedPlayer then
		return false
	end

	local canMoveToPlayer =
		NpcUtils.canMoveTo(guard, chasedChar:GetPivot().Position, { chasedChar }, GameParameters.raycastDebug)
	-- print("can move to Player: ", canMoveToPlayer)
	return canMoveToPlayer
end

local function shouldCancelAttack(context: Context): boolean
	local guard: Model = context.character
	local attackedPlayer: Player = context.targetPlayer
	local attackedChar: Model = attackedPlayer.character
	local canSeeAttackedPlayer =
		NpcUtils.canSeeCharacter(guard, attackedChar, ATTACK_RANGE, nil, GameParameters.raycastDebug)
	if canSeeAttackedPlayer then
		local canMoveToPlayer =
			NpcUtils.canMoveTo(guard, attackedChar:GetPivot().Position, { attackedChar }, GameParameters.raycastDebug)
		-- warn("can move to player: ", canMoveToPlayer)
		if canMoveToPlayer then
			return false
		end
	end
	-- context.targetPlayer = nil
	return true
end

local function shouldCancelChase(context: Context): boolean
	if character:GetAttribute("IsChasing") then
		return false
	end

	local guard: Model = context.character
	local chasedPlayer: Player = context.targetPlayer
	local chasedChar: Model = chasedPlayer.character
	local canSeeChasedPlayer =
		NpcUtils.canSeeCharacter(guard, chasedChar, CHASE_RANGE, nil, GameParameters.raycastDebug)

	if not canSeeChasedPlayer then
		return true
	end
	return false
end

-- Create transitions.
local transitions = {
	-- If a player is close enough, attack.  Not already chasing.
	{
		startStates = { Idle, WalkToRandomFlag },
		endState = Attack,
		test = isAnyPlayerNearbyForAttack,
	},
	-- If a player is nearby and in view, start chasing.
	{
		startStates = { Idle, WalkToRandomFlag },
		endState = Chase,
		test = isAnyPlayerNearbyForChase,
	},
	-- check if chased player is close enough to attack
	{
		startStates = { Chase },
		endState = Attack,
		test = canAttackChasedPlayer,
	},
	-- If player gets away, stop attacking..
	-- for now, just go into idle if attack is not possible.  The next tick will test again for attack and chase
	{
		startStates = { Attack },
		endState = Idle,
		test = shouldCancelAttack,
	},
	-- If player is not in chase view AND not currently pathfinding (isChasing), stop chasing..
	{
		startStates = { Chase },
		endState = Idle,
		test = shouldCancelChase,
	},
	-- When idle timer is done, walk to a flag.
	{
		startStates = { Idle },
		endState = WalkToRandomFlag,
		test = isIdleTimerDone,
	},
	-- When we reach the flag, idle.
	{
		startStates = { WalkToRandomFlag },
		endState = Idle,
		test = isNearTargetFlag,
	},
}

-- Make the state machine.
local defenderStateMachine: StateMachine = {
	name = "Defender",
	activeState = Idle,
	transitions = transitions,
	context = {
		character = character,
		humanoid = humanoid,
		humanoidRootPart = humanoidRootPart,
		currentFlagNumber = 1,
		targetFlag = nil,
		targetPlayer = nil,
		origTargetPosition = nil,
		idleStartTime = os.clock(),
		lastAttackTime = 0,
	},
}

character:SetAttribute("state", defenderStateMachine.activeState.name)
character:SetAttribute("IsChasing", false)
character:SetAttribute("IsAttacking", false)

--print(defenderStateMachine)
-- Tick the state machine every heartbeat.
RunService.Heartbeat:Connect(function()
	SimpleStateMachine.tick(defenderStateMachine)
end)
