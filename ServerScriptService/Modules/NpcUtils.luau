const Players = game:GetService("Players")

local NpcUtils = {}

local function visualizeRay(character: Model, origin: Vector3, endPosition: Vector3, color: Color3, duration: number?)
	local distance = (endPosition - origin).Magnitude

	-- Create the visual part
	local part = Instance.new("Part")
	part.Name = `{character.Name}-RayVisualizer`
	part.Material = Enum.Material.Neon -- Makes it glow nicely
	part.Color = color
	part.Shape = Enum.PartType.Block
	part.Size = Vector3.new(0.1, 0.1, distance)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 0.8
	-- part.Parent = character
	part.Parent = workspace.ActiveMap.RayVisualFolder -- Visualize in the world, not attached to the character, which screws up extent size

	-- Position it right in the middle, facing the origin
	part.CFrame = CFrame.lookAt(origin + (endPosition - origin) / 2, origin)
	--part.Parent = activeMap

	-- Remove it after duration seconds
	if duration and duration > 0 then
		task.delay(duration, function()
			part:Destroy()
		end)
	end
end

local function visualizeBlock(
	character: Model,
	origin: Vector3,
	endPosition: Vector3,
	size: Vector3,
	color: Color3,
	duration: number?
)
	local distance = (endPosition - origin).Magnitude

	-- Create the visual part
	local part = Instance.new("Part")
	part.Name = `{character.Name}-BlockVisualizer`
	part.Material = Enum.Material.Neon -- Makes it glow nicely
	part.Color = color
	part.Shape = Enum.PartType.Block
	part.Size = Vector3.new(size.X, size.Y, distance)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1 -- turn off for now, it is too intrusive
	part.Parent = workspace.ActiveMap.RayVisualFolder -- Visualize in the world, not attached to the character, which screws up extent size

	-- Position it right in the middle, facing the origin
	part.CFrame = CFrame.lookAt(origin + (endPosition - origin) / 2, origin)
	--part.Parent = activeMap

	-- Remove it after duration seconds
	if duration and duration > 0 then
		task.delay(duration, function()
			-- part.Transparency = 1
			--part.CFrame = CFrame.new(0, -1000, 0) -- Move it off-screen
			--part.Parent = character
			part:Destroy()
		end)
	end
end

function NpcUtils.calcDistanceDown(position, character, exclusionList, visualize: boolean?)
	visualize = visualize or false

	local raycastParams = RaycastParams.new()
	if exclusionList and type(exclusionList) == "table" then
		if character then
			table.insert(exclusionList, character)
		end
		raycastParams.ExcludeInstances = exclusionList
	elseif character then
		raycastParams.ExcludeInstances = { character }
	end

	local rayOrigin = position
	local rayDirection = Vector3.new(0, -100, 0)
	local raycastResult = workspace:Raycast(rayOrigin, rayDirection, raycastParams)
	if raycastResult then
		if visualize then
			-- print(raycastResult)
			visualizeRay(character, rayOrigin, raycastResult.Position, Color3.new(0.019608, 0.533333, 0.215686), 0.2)
		end
		local distance = (rayOrigin - raycastResult.Position).Magnitude
		if character then
			distance = distance + character.HumanoidRootPart:getPivot().Position.Y
		end
		return distance, raycastResult.Position
	end
	return 100
end

function NpcUtils.canSee(viewChar, target, detectionDistance, exclusionList, visualize: boolean?)
	detectionDistance = detectionDistance or 100
	visualize = visualize or false

	local raycastParams = RaycastParams.new()
	if exclusionList and type(exclusionList) == "table" then
		table.insert(exclusionList, viewChar)
		raycastParams.ExcludeInstances = exclusionList
	else
		raycastParams.ExcludeInstances = { viewChar }
	end
	local head = viewChar:FindFirstChild("Head")
	local charEyePosition
	if head:IsA("MeshPart") then
		charEyePosition = head.Position
	elseif head:IsA("Model") then
		charEyePosition = head:FindFirstChild("Handle").Position
	else
		-- if can't find head, just take character getPivot and go up 2 studs
		charEyePosition = viewChar:GetPivot().Position + Vector3.new(0, 2, 0)
	end

	local rayDirection = (target:GetPivot().Position - charEyePosition).Unit * detectionDistance
	local raycastResult = workspace:Raycast(charEyePosition, rayDirection, raycastParams)

	if raycastResult then
		if visualize then
			-- visualizeRay(viewChar, charEyePosition, target:GetPivot().Position, Color3.new(0, 0, 1), 0)
			visualizeRay(
				viewChar,
				charEyePosition,
				raycastResult.Position,
				Color3.new(0.941176, 0.952941, 0.192157),
				0.2
			)
		end
		local targetTest
		if target.Parent and target.Parent:IsA("Model") and target.Parent:FindFirstChildOfClass("Humanoid") then
			targetTest = target.Parent
		else
			targetTest = target
		end
		if raycastResult.Instance:IsDescendantOf(targetTest) then
			return true
		else
			return false
		end
	end
	return false
end

function NpcUtils.canSeeCharacter(
	viewChar,
	targetCharacter,
	detectionDistance,
	exclusionList,
	visualize: boolean?
): boolean
	visualize = visualize or false
	if not targetCharacter or not targetCharacter:FindFirstChild("Humanoid") then
		return false
	end
	-- loop through the body parts, and check if any of them are visible
	for _, part in ipairs(targetCharacter:GetDescendants()) do
		if part:IsA("BasePart") then
			if NpcUtils.canSee(viewChar, part, detectionDistance, exclusionList, visualize) then
				return true
			end
		end
	end
	return false
end

function NpcUtils.isGrounded(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("No humanoid found in character")
		return false
	end

	-- 1. Catch the exact frame a jump is queued before leaving the floor
	if humanoid.Jump then
		return false
	end

	-- 2. Catch mid-air jumps and walking off ledges
	if humanoid.FloorMaterial == Enum.Material.Air then
		return false
	end

	-- 3. Optional safety net in case the NPC tripped/ragdolled on terrain
	local state = humanoid:GetState()
	if state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Physics then
		return false
	end

	return true
end

function NpcUtils.canMoveTo(character: Model, targetPosition: Vector3, exclusionList, visualize: boolean?): boolean
	visualize = visualize or false
	if not NpcUtils.isGrounded(character) then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("No humanoid found in character")
		return false
	end
	local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoidRootPart then
		warn("No HumanoidRootPart found in character")
		return false
	end
	const startingPos = humanoidRootPart.Position
	const lineToTarget = targetPosition - startingPos
	-- stepSize is based on the character's hip height, which is the max step up/down that the character can handle
	const hipHeight = if humanoid.HipHeight > 0 then humanoid.HipHeight else 1.5
	const stepSize = hipHeight
	local _distanceDown, floorPosition =
		NpcUtils.calcDistanceDown(humanoidRootPart.Position, character, exclusionList, visualize)
	local compareY = floorPosition.Y
	-- loop through the lineToTarget, incrementing by the stepSize
	for i = stepSize, lineToTarget.Magnitude, stepSize do
		local testPos = startingPos + lineToTarget.Unit * i
		-- check for steps down that are too steep.
		local testY = compareY + hipHeight + 0.05
		testPos = Vector3.new(testPos.X, testY, testPos.Z)
		_distanceDown, floorPosition = NpcUtils.calcDistanceDown(testPos, character, exclusionList, visualize)
		if math.abs(compareY - floorPosition.Y) > hipHeight then
			return false
		end

		-- check for steps up that are too steep.
		-- use blockcast to check if there is a part above the testPos that would block the character from moving up to that position
		local blockcastParams = RaycastParams.new()
		if exclusionList and type(exclusionList) == "table" then
			table.insert(exclusionList, character)
			blockcastParams.ExcludeInstances = exclusionList
		else
			blockcastParams.ExcludeInstances = { character }
		end

		local charSize = character:GetExtentsSize()
		-- print("charSize: ", charSize)
		local blockPos = Vector3.new(testPos.X, compareY + hipHeight + charSize.Y / 2, testPos.Z)
		local blockCFrame = CFrame.lookAt(blockPos, targetPosition)
		local blockDirection = (targetPosition - blockPos).Unit * stepSize
		local blockcastResult = workspace:Blockcast(blockCFrame, charSize, blockDirection, blockcastParams)
		-- print("Blockcast result: ", blockcastResult)
		if blockcastResult then
			local endPosition = blockPos + blockDirection
			visualizeBlock(
				character,
				blockCFrame.Position,
				endPosition,
				charSize,
				Color3.new(0.901961, 0.129412, 0.207843),
				0.1
			)
			return false
		end

		compareY = floorPosition.Y
	end

	return true
end

function NpcUtils.getNearestPlayer(
	char: Model,
	detectionDistance: number?,
	mustSeeFlag: boolean?,
	visualize: boolean?
): (Player, number)
	detectionDistance = detectionDistance or 0 -- 0 means any distance is allowed
	mustSeeFlag = mustSeeFlag or false
	visualize = visualize or false

	local charPosition: Vector3 = char:GetPivot().Position
	local nearbyPlayer: Player? = nil
	local nearestDistance: number = if detectionDistance > 0 then detectionDistance else math.huge

	for _, player in Players:GetPlayers() do
		local playerCharacter = player.Character :: Model
		if not playerCharacter then
			continue
		end
		if not player:GetAttribute("ready") then
			continue
		end
		local plrHumanoid = playerCharacter:FindFirstChild("Humanoid") :: Humanoid
		local plrRootPart = playerCharacter:FindFirstChild("HumanoidRootPart")
		if not plrHumanoid or plrHumanoid.Health <= 0 or not plrRootPart then
			continue
		end

		local playerPosition = playerCharacter:GetPivot().Position
		local playerDistance = (charPosition - playerPosition).Magnitude
		if playerDistance > nearestDistance then
			continue
		end
		if mustSeeFlag and not NpcUtils.canSeeCharacter(char, playerCharacter, detectionDistance, nil, visualize) then
			continue
		end
		-- we passed all the tests, this is the current nearest player
		nearbyPlayer = player
		nearestDistance = playerDistance
	end
	if nearbyPlayer then
		return nearbyPlayer, nearestDistance
	else
		return nil, nil
	end
end

return NpcUtils
