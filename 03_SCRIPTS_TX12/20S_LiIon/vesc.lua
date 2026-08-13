-- vesc_20s_liion.lua
-- EdgeTX 2.8 telemetry screen for Radiomaster TX12 (128x64)
-- Copy to SD: SCRIPTS/TELEMETRY/vesc.lua  (rename OK: keep .lua)
-- Model Setup -> Display -> add page -> Script -> vesc
--
-- Battery: 20S LION (20S LiPo)
-- Shows: BAT%, phase A, peak phase A, physical RPM
-- Needs FC: SERIAL6_PROTOCOL=60, RC_OPTIONS bit8=256, VESC_POLES for RPM

local BAT_CELLS = 20

local LIPO_CURVE = {
  { 4.20, 100 },
  { 4.15,  95 },
  { 4.10,  90 },
  { 4.00,  80 },
  { 3.90,  70 },
  { 3.80,  55 },
  { 3.75,  45 },
  { 3.70,  35 },
  { 3.60,  20 },
  { 3.50,  10 },
  { 3.40,   5 },
  { 3.30,   0 },
}

local VESC_TIMEOUT_TICKS = 500
local SRC_BATT = "Batt"

local vesc = {
  ok = false,
  seen = false,
  vin = 0,
  phaseA = 0,
  rpm = 0,
  fault = 0,
  lastRx = 0,
}

local peakPhaseA = 0
local msgFlash = nil
local msgUntil = 0

local function u16be(p, i)
  return p[i] * 256 + p[i + 1]
end

local function s16be(p, i)
  local v = p[i] * 256 + p[i + 1]
  if v >= 32768 then
    v = v - 65536
  end
  return v
end

local function s32be(p, i)
  local v = ((p[i] * 256 + p[i + 1]) * 256 + p[i + 2]) * 256 + p[i + 3]
  if v >= 2147483648 then
    v = v - 4294967296
  end
  return v
end

local function decodeVesc(packet)
  if packet == nil or packet[1] ~= 0xF3 or packet[2] ~= 1 then
    return
  end
  if packet[24] == nil then
    return
  end
  local flags = packet[3]
  -- Always accept payload (hold-last). Flag bit0 only drives OK / STALE header.
  vesc.vin = u16be(packet, 4) / 10
  vesc.phaseA = s16be(packet, 8) / 10
  vesc.rpm = s32be(packet, 16)
  vesc.fault = packet[24]
  vesc.ok = (flags % 2) == 1
  vesc.seen = true
  vesc.lastRx = getTime()
  local a = math.abs(vesc.phaseA)
  if a > peakPhaseA then
    peakPhaseA = a
  end
end

local function popCrsf()
  while true do
    local command, packet = crossfireTelemetryPop()
    if command == nil then
      break
    end
    if command == 0x80 and packet ~= nil then
      decodeVesc(packet)
    end
  end
end

local function dataFresh()
  return vesc.seen and vesc.lastRx ~= 0 and (getTime() - vesc.lastRx) <= VESC_TIMEOUT_TICKS
end

local function refreshTimeout()
  if not dataFresh() then
    vesc.ok = false
  end
end

local function interpolateCurve(curve, cellV)
  if cellV >= curve[1][1] then
    return curve[1][2]
  end
  local n = #curve
  if cellV <= curve[n][1] then
    return curve[n][2]
  end
  for i = 1, n - 1 do
    local v0 = curve[i][1]
    local p0 = curve[i][2]
    local v1 = curve[i + 1][1]
    local p1 = curve[i + 1][2]
    if cellV <= v0 and cellV >= v1 then
      local span = v0 - v1
      if span <= 0 then
        return p1
      end
      return p0 + (p1 - p0) * ((v0 - cellV) / span)
    end
  end
  return 0
end

local function batteryPercent(totalV, cells)
  if totalV == nil or totalV <= 0 or cells == nil or cells < 3 then
    return nil
  end
  local pct = interpolateCurve(LIPO_CURVE, totalV / cells)
  if pct < 0 then
    pct = 0
  end
  if pct > 100 then
    pct = 100
  end
  return math.floor(pct + 0.5)
end

local function batteryNow()
  if dataFresh() and vesc.vin > 0 then
    return vesc.vin, "VESC"
  end
  local batt = getValue(SRC_BATT)
  if batt ~= nil and batt > 0 then
    return batt, "FC"
  end
  return nil, nil
end

local function fmt1(v)
  local x = math.floor(v * 10 + (v >= 0 and 0.5 or -0.5))
  local neg = x < 0
  if neg then
    x = -x
  end
  local whole = math.floor(x / 10)
  local frac = x - whole * 10
  local s = tostring(whole) .. "." .. tostring(frac)
  if neg then
    s = "-" .. s
  end
  return s
end

local function flash(msg)
  msgFlash = msg
  msgUntil = getTime() + 100
end

local function drawBar(x, y, w, h, pct)
  lcd.drawRectangle(x, y, w, h, 0)
  if pct == nil then
    return
  end
  local fill = math.floor((w - 2) * pct / 100 + 0.5)
  if fill < 0 then
    fill = 0
  end
  if fill > (w - 2) then
    fill = w - 2
  end
  if fill > 0 then
    lcd.drawFilledRectangle(x + 1, y + 1, fill, h - 2, 0)
  end
end

local function drawScreen()
  lcd.clear()
  popCrsf()
  refreshTimeout()

  local fresh = dataFresh()
  local batV, batSrc = batteryNow()
  local pct = batteryPercent(batV, BAT_CELLS)

  if fresh and vesc.ok then
    if vesc.fault ~= 0 then
      lcd.drawText(0, 0, "VESC F" .. tostring(vesc.fault), INVERS)
    else
      lcd.drawText(0, 0, "VESC OK", 0)
    end
  elseif fresh then
    lcd.drawText(0, 0, "VESC ..", 0)
  else
    lcd.drawText(0, 0, "VESC --", INVERS)
  end
  lcd.drawText(70, 0, "20S LION", SMLSIZE)

  local y1 = 11
  if pct ~= nil then
    lcd.drawText(0, y1, "BAT " .. tostring(pct) .. "%", MIDSIZE)
  else
    lcd.drawText(0, y1, "BAT --%", MIDSIZE)
  end
  if batV ~= nil then
    local tag = fmt1(batV) .. "V"
    if batSrc == "FC" then
      tag = tag .. "*"
    end
    lcd.drawText(78, y1 + 2, tag, SMLSIZE)
  end
  drawBar(0, 27, 128, 5, pct)

  local y2 = 34
  lcd.drawText(0, y2, "PH", SMLSIZE)
  if fresh then
    lcd.drawText(18, y2 - 1, fmt1(math.abs(vesc.phaseA)) .. "A", MIDSIZE)
  else
    lcd.drawText(18, y2 - 1, "--.-A", MIDSIZE)
  end

  local y3 = 48
  lcd.drawText(0, y3, "MAX", SMLSIZE)
  if peakPhaseA > 0 then
    lcd.drawText(24, y3, fmt1(peakPhaseA) .. "A", 0)
  else
    lcd.drawText(24, y3, "--.-A", 0)
  end

  lcd.drawText(70, y3, "RPM", SMLSIZE)
  if fresh then
    if vesc.rpm ~= 0 then
      lcd.drawText(92, y3, tostring(math.floor(math.abs(vesc.rpm) + 0.5)), 0)
    else
      lcd.drawText(92, y3, "POLES", SMLSIZE)
    end
  else
    lcd.drawText(92, y3, "--", 0)
  end

  if msgFlash ~= nil and getTime() < msgUntil then
    lcd.drawText(40, 0, msgFlash, INVERS + SMLSIZE)
  end
end

local function init()
  peakPhaseA = 0
end

local function background()
  popCrsf()
  refreshTimeout()
  if dataFresh() then
    local a = math.abs(vesc.phaseA)
    if a > peakPhaseA then
      peakPhaseA = a
    end
  end
end

local function run(event)
  if event == EVT_ENTER_LONG then
    peakPhaseA = 0
    flash("MAX=0")
  end
  drawScreen()
  return 0
end

return { init = init, run = run, background = background }
