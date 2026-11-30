
local StartGoods_size = 4 * 3 * 25

local GAME_MODE_INDEX = {
  normal      = 0,
  crusader    = 1,
  deathmatch  = 2,
}

local StartingResource = {
  wood = 2,
  hop = 3,
  stone = 4,
  
  iron = 6,
  pitch = 7,

  wheat = 9,
  bread = 10,
  cheese = 11,
  meat = 12,
  fruit = 13,
  beer = 14,
  -- gold = 15,
  flour = 16,
  bows = 17,
  crossbows = 18,
  spears = 19,
  pikes = 20,
  maces = 21,
  swords = 22,
  leatherarmor = 23,
  metalarmor = 24,
}

local function translateResourceKey(k) 
  if type(k) == "string" then
    local tk = StartingResource[k]
    if tk == nil then
      error("Unknown key: " .. tostring(k))
    end

    return tk
  end

  if type(k) == "number" then return k end

  error("Invalid key: " .. tostring(k))
end

local IntegerArrayMarshal = {
  new = function(offset, translateKey)

    return setmetatable(
      {},
      {
        __index = function(self, k)
          local addr = offset + (translateKey(k)*4)
          log(2, "[startGoods] Reading: " .. tostring(addr))
          return core.readInteger(string.format("0x%X", addr))
        end,
        __newindex = function(self, k, v)
          local addr = offset + (translateKey(k)*4)
          v = tonumber(v)
          if v == nil then return end
          log(2, "[startGoods] Writing: " .. tostring(string.format("0x%X", addr)) .. " value: " .. tostring(v))
          core.writeInteger(addr, v)
        end
      }
    )
  end
}

local addr_StartGoods, vanillaStartGoods
local StartGoodsMarshal = {}

local function bindGoods()
  if addr_StartGoods then return true end
  -- The game copies 25 goods from its 100-byte mode rows.
  local ok, site = pcall(core.AOBScan,
    "8D B1 ? ? ? ? B9 19 00 00 00 BF ? ? ? ? F3 A5 89 15 ? ? ? ?")
  local address = ok and core.readInteger(site + 2) + 100
  if not address or not core.matchesAOB("00 00 00 00 00 00 00 00 64 00 00 00 00 00 00 00 32 00 00 00", address) then
    log(ERROR, "Start Resources goods are off: " .. (ok and "unexpected goods table layout" or "not found"))
    return false
  end
  vanillaStartGoods = core.readBytes(address, StartGoods_size)
  for mode, index in pairs(GAME_MODE_INDEX) do
    StartGoodsMarshal[mode] = IntegerArrayMarshal.new(address + 4 * 25 * index, translateResourceKey)
  end
  addr_StartGoods = address
  return true
end

local balance = {
  majorHumanAdvantage = 0,
  minorHumanAdvantage = 1,
  noAdvantage = 2,
  minorComputerAdvantage = 3,
  majorComputerAdvantage = 4,
}

local playerTypes =  {
  human = 0,
  computer = 1,
}

local addr_StartGold
local StartGoldMarshal = {}

local function bindGold()
  if addr_StartGold then return true end
  -- The paired loads use an eight-byte row for human and computer gold.
  local ok, site = pcall(core.AOBScan,
    "8B 04 D5 ? ? ? ? EB 20 39 3C 9D ? ? ? ? 74 20 A1 ? ? ? ? 8B 15 ? ? ? ? 8D 14 82 03 D0 8B 04 D5 ? ? ? ? 0F AF C1")
  local address = ok and core.readInteger(site + 3) + 48
  if not address or core.readInteger(site + 37) ~= address - 44
    or not core.matchesAOB("40 1F 00 00 D0 07 00 00 A0 0F 00 00 D0 07 00 00", address) then
    log(ERROR, "Start Resources gold is off: " .. (ok and "unexpected gold table layout" or "not found"))
    return false
  end
  for mode, modeIndex in pairs(GAME_MODE_INDEX) do
    StartGoldMarshal[mode] = {}
    for level, levelIndex in pairs(balance) do
      StartGoldMarshal[mode][level] = IntegerArrayMarshal.new(
        address + 4 * (modeIndex * 5 + levelIndex) * 2, function(key) return playerTypes[key] end)
    end
  end
  addr_StartGold = address
  return true
end

local function isTable(value, field)
  if type(value) == "table" then return true end
  log(ERROR, "Start Resources " .. field .. " must be a table.")
  return false
end

local function isCount(value, field)
  if type(value) ~= "number" then
    log(ERROR, "Start Resources " .. field .. " must be a number.")
  elseif not math.tointeger(value) or value < 0 or value > 1000000 then
    log(WARNING, "Invalid Start Resources " .. field .. "; keeping the game value.")
  else
    return true
  end
  return false
end

return {
  setStartGoods = function(startGoods)
    if not isTable(startGoods, "goods") or not bindGoods() then return end
    for gamemode, goods in pairs(startGoods) do
      if StartGoodsMarshal[gamemode] == nil then
        log(WARNING, tostring(gamemode) .. " is not a valid goods game mode")
      elseif isTable(goods, "goods mode") then
        for goodname, count in pairs(goods) do
          if StartingResource[goodname] == nil then
            log(WARNING, tostring(goodname) .. " is not a valid goods name")
          elseif isCount(count, "goods count") then
            StartGoodsMarshal[gamemode][goodname] = count
          end
        end
      end
    end
  end,
  
  setStartGold = function(startGold)
    if not isTable(startGold, "gold") or not bindGold() then return end
    for gamemode, fairnesses in pairs(startGold) do
      if GAME_MODE_INDEX[gamemode] == nil then
        log(WARNING, tostring(gamemode) .. " is not a valid gold game mode")
      elseif isTable(fairnesses, "gold mode") then
        for fairness, playertypes in pairs(fairnesses) do
          if balance[fairness] == nil then
            log(WARNING, tostring(fairness) .. " is not a valid gold fairness level")
          elseif isTable(playertypes, "gold fairness level") then
            for playertype, count in pairs(playertypes) do
              if playerTypes[playertype] == nil then
                log(WARNING, tostring(playertype) .. " is not a valid player type")
              elseif isCount(count, "gold count") then
                StartGoldMarshal[gamemode][fairness][playertype] = count
              end
            end
          end
        end
      end
    end
  end,
  
  resetStartGoods = function()
    if addr_StartGoods then core.writeBytes(addr_StartGoods, vanillaStartGoods) end
  end,
  
  
  getStartGood = function(gamemode, goodname)
    if bindGoods() then return StartGoodsMarshal[gamemode][goodname] end
  end,

  setStartGood = function(gamemode, goodname, goodcount)
    if bindGoods() and isCount(goodcount, "goods count") then
      StartGoodsMarshal[gamemode][goodname] = goodcount
    end
  end,
}