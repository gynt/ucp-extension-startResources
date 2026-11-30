-- starting troops get loaded for example here: SHC 0044211c

--[[ IDs and Constants ]]--

local START_TROOPS_INDEX = {
  EuropArcher   = 0,
  Crossbowman   = 1,
  Spearman      = 2,
  Pikeman       = 3,
  Maceman       = 4,
  Swordsman     = 5,
  Knight        = 6,
  Unknown       = 7,     -- missing 7? -> nothing spawns? -> keep it supported, maybe someone wants to test something
  Engineer      = 8,
  Monk          = 9,
  ArabArcher    = 10,
  Slave         = 11,
  Slinger       = 12,
  Assassin      = 13,
  HorseArcher   = 14,
  ArabSwordsman = 15,
  FireThrower   = 16,
  FireBallista  = 17,    -- unmanned, maybe it is not used? Why no catapults?

  --[[
    - spawns two waves max (18), using the "default" start troops at least in normal match
    - nature (europe, arab) of the troops in singleplayer is those of the player lord
    - they do not count separately, having more than 18 spawns a bugged archer
    NOT TESTED: other modes, multiplayer, leave it at that
  ]] --
  --SimpleStart1    = 18 ,
  --SimpleStart2    = 19 ,
}
-- I am kinda wondering, if some of the values are actually not used as int? The lack of catapults...

local GAME_MODE_INDEX = {
  normal     = 0,
  crusader   = 1,
  deathmatch = 2,
}


--[[ Variables ]]--

local vanillaStartTroops = {}


--[[ Addresses and Hooks ]]--

local ptrStartTroopsArray

local function getModeAddress(aiIndex, modeIndex)
  return ptrStartTroopsArray + (aiIndex * 60 + modeIndex * 20) * 4
end

local function bindTroops()
  if ptrStartTroopsArray then return true end
  local ok, site = pcall(core.AOBScan, "8D BF ? ? ? ? C7 44 24 1C 14")
  if not ok then
    log(ERROR, "Start Resources troops are off: not found")
    return false
  end
  local address = core.readInteger(site + 2) + 0x140
  local last = address + ((18 * 60 + 2 * 20 + 19) * 4)
  if not core.matchesAOB("? ? ? ?", last) then
    log(ERROR, "Start Resources troops are off: troops table is outside the game image.")
    return false
  end
  ptrStartTroopsArray = address
  for aiIndex = 17, 18 do
    vanillaStartTroops[aiIndex] = {}
    for _, modeIndex in pairs(GAME_MODE_INDEX) do
      local counts = {}
      local address = getModeAddress(aiIndex, modeIndex)
      for index = 0, 19 do
        counts[index] = core.readInteger(address + index * 4)
      end
      vanillaStartTroops[aiIndex][modeIndex] = counts
    end
  end
  return true
end

--[[ Functions ]]--

local function resolveLordType(lordType)
  if lordType == "crusader" then
    return 18 - 1
  elseif lordType == "arabian" then
    return 19 - 1
  else
    log(WARNING, "Unknown Start Resources lord type; using Crusader: " .. tostring(lordType))
    
    return 18-1
  end  
end

local function setStartTroopsForMode(aiIndex, modeIndex, valueTable)
  local valueTable = valueTable or vanillaStartTroops[aiIndex][modeIndex]
  local startAddress = getModeAddress(aiIndex, modeIndex)
  for index, value in pairs(valueTable) do
    log(VERBOSE, "Setting troop value of AI " .. tostring(aiIndex) .. " in mode " .. tostring(modeIndex) .. " of unit type " .. tostring(index) .. " to " .. tostring(value))
    core.writeInteger(startAddress + index * 4, value)
  end
end

local function resetStartTroops(lordType)
  if not bindTroops() then return end
  local indexToReset = resolveLordType(lordType)

  setStartTroopsForMode(indexToReset, GAME_MODE_INDEX.normal, nil)
  setStartTroopsForMode(indexToReset, GAME_MODE_INDEX.crusader, nil)
  setStartTroopsForMode(indexToReset, GAME_MODE_INDEX.deathmatch, nil)
end

local function resolveValueTable(source, defaults)
  local valueTable = {
    [0] = 0,
    [1] = 0,
    [2] = 0,
    [3] = 0,
    [4] = 0,
    [5] = 0,
    [6] = 0,
    [7] = 0,
    [8] = 0,
    [9] = 0,
    [10] = 0,
    [11] = 0,
    [12] = 0,
    [13] = 0,
    [14] = 0,
    [15] = 0,
    [16] = 0,
    [17] = 0,
    [18] = 0,
    [19] = 0,
  }

  for troopName, troopValue in pairs(source) do
    local troopIndex = START_TROOPS_INDEX[troopName]
    if troopIndex == nil then
      log(WARNING, string.format("Unable to resolve start troop name: '%s'. Ignored.", troopName))
    elseif type(troopValue) ~= "number" then
      log(ERROR, "Start Resources troop count for " .. troopName .. " must be a number.")
      valueTable[troopIndex] = defaults[troopIndex]
    elseif not math.tointeger(troopValue) or troopValue < 0 or troopValue > 1000 then
      log(WARNING, "Invalid Start Resources troop count for " .. troopName .. "; keeping the game value.")
      valueTable[troopIndex] = defaults[troopIndex]
    else
      valueTable[troopIndex] = troopValue
    end
  end

  return valueTable
end


local function setStartTroops(lordType, startTroops)

  if type(startTroops) ~= "table" then
    log(ERROR, "Start Resources lord troops must be a table.")
    return
  end
  if not bindTroops() then return end
  local indexToReplace = resolveLordType(lordType)

  for modeName, modeTable in pairs(startTroops) do
    local modeIndex = GAME_MODE_INDEX[modeName]
    if modeIndex == nil then
      log(WARNING, string.format("Unable to resolve start troop game mode: '%s'. Ignored.", modeName))
    elseif type(modeTable) ~= "table" then
      log(ERROR, "Start Resources troop mode " .. modeName .. " must be a table.")
    else
      setStartTroopsForMode(indexToReplace, modeIndex, resolveValueTable(modeTable, vanillaStartTroops[indexToReplace][modeIndex]))
    end
  end

end

local function setStartTroopsFromConfig(startTroops)
  if type(startTroops) ~= "table" then
    log(ERROR, "Start Resources troops must be a table.")
    return
  end
  if not bindTroops() then return end
  for lordType, troops in pairs(startTroops) do
    log(VERBOSE, "Setting start troops for lord type " .. tostring(lordType))
    setStartTroops(lordType, troops)
  end
end


return {
  resetStartTroops = resetStartTroops,
  setStartTroops   = setStartTroops,
  setStartTroopsFromConfig = setStartTroopsFromConfig,
}
