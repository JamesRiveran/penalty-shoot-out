-- Penalties (Love2D 11.x) con overlay, marcador, modal y ajustes visuales
-- Colisión rectangular del portero (dinámica) + dibujo del rectángulo en modo debug (F1)

local GOAL_LEFT   = 125
local GOAL_RIGHT  = 670
local GOAL_TOP    = 220
local GOAL_BOTTOM = 490

local GK_START_X  = 405
local GK_START_Y  = 400

local GK_MARGIN_X = 35
local GK_MARGIN_Y = 25

local MAX_SHOTS_DISPLAY = 5

local BALL_SCALE      = 0.07         
local BALL_START_Y_FR = 0.90         
local KICK_MIN_DELTAY = 100         

local DEBUG = false
local debugFont, font
local screenWidth, screenHeight
local images
local sound_ambiente, sound_kick
local gameState          
local ball
local goalkeeper
local score
local resultTimer
local lastResult
local shotHistory = {}    

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi else return v end end
function math.sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end

local function drawTextShadow(text, x, y)
  love.graphics.setColor(0,0,0,0.8); love.graphics.print(text, x+2, y+2)
  love.graphics.setColor(1,1,1,1);   love.graphics.print(text, x, y)
end

local function inside(mx,my,rect)
  return mx>=rect.x and mx<=rect.x+rect.w and my>=rect.y and my<=rect.y+rect.h
end

local function rectsOverlap(ax,ay,aw,ah, bx,by,bw,bh)
  return ax < bx+bw and bx < ax+aw and ay < by+bh and by < ay+ah
end

local GK_TARGETS = {}
local function recomputeGKTargets()
  local L,R,T,B = GOAL_LEFT, GOAL_RIGHT, GOAL_TOP, GOAL_BOTTOM
  local cx, cy = (L+R)/2, (T+B)/2
  GK_TARGETS = {
    { x = L + GK_MARGIN_X, y = T + GK_MARGIN_Y, label = "1 Izq Sup" },
    { x = R - GK_MARGIN_X, y = T + GK_MARGIN_Y, label = "2 Der Sup" },
    { x = L + GK_MARGIN_X, y = B - GK_MARGIN_Y, label = "3 Izq Inf" },
    { x = R - GK_MARGIN_X, y = B - GK_MARGIN_Y, label = "4 Der Inf" },
    { x = cx,               y = cy,              label = "5 Centro"  },
  }
end

local function getGKRect()
  local gkImg = goalkeeper.diving and images.portero_diving or images.portero
  local gkW = gkImg:getWidth()  * goalkeeper.scale
  local gkH = gkImg:getHeight() * goalkeeper.scale
  local rectW = gkW * 0.55      
  local rectH = gkH * 1.20      
  return {
    x = goalkeeper.x - rectW/2,
    y = goalkeeper.y - rectH/2,
    w = rectW,
    h = rectH
  }
end

local function getSummaryLayout()
  local W, H = 460, 240
  local x = (screenWidth - W) / 2
  local y = (screenHeight - H) / 2
  local gap  = 20
  local btnW, btnH = 180, 46
  local btnY = y + H - btnH - 20
  local btn1x = x + (W - (btnW*2 + gap)) / 2
  local btn2x = btn1x + btnW + gap
  return {
    x = x, y = y, W = W, H = H,
    again = { x = btn1x, y = btnY, w = btnW, h = btnH },
    exit  = { x = btn2x, y = btnY, w = btnW, h = btnH }
  }
end

local function drawButtonRect(b, label, baseColor)
  local mx, my = love.mouse.getPosition()
  local hover = inside(mx,my,b)
  love.graphics.setColor(baseColor[1], baseColor[2], baseColor[3], hover and 1 or 0.9)
  love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8, 8)
  love.graphics.setColor(1,1,1,0.85)
  love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 8, 8)
  local tw = love.graphics.getFont():getWidth(label)
  local th = love.graphics.getFont():getHeight()
  drawTextShadow(label, b.x + (b.w - tw)/2, b.y + (b.h - th)/2)
end

function love.load()
  love.window.setTitle("Penalties")
  love.window.setMode(800, 600)

  images = {
    background      = love.graphics.newImage("background.png"),
    portero         = love.graphics.newImage("goalkeeper.png"),
    portero_diving  = love.graphics.newImage("penalti.png"),
    balon           = love.graphics.newImage("ball.png")
  }

  sound_ambiente = love.audio.newSource("background_music.ogg", "stream")
  sound_ambiente:setLooping(true)
  love.audio.play(sound_ambiente)

  sound_kick = love.audio.newSource("ball-kick.mp3", "static")

  screenWidth, screenHeight = love.graphics.getWidth(), love.graphics.getHeight()
  gameState = "menu"

  local startY = screenHeight * BALL_START_Y_FR
  ball = {
    x = screenWidth/2, y = startY,
    startX = screenWidth/2, startY = startY,
    targetX = screenWidth/2, targetY = screenHeight*0.3,
    moving = false, speed = 420,
    scale = BALL_SCALE
  }

  goalkeeper = {
    x = GK_START_X, y = GK_START_Y,
    targetX = GK_START_X, targetY = GK_START_Y,
    diving = false, scale = 0.4
  }

  score = {goals=0, attempts=0}
  resultTimer = 0
  font = love.graphics.newFont(20)
  debugFont = love.graphics.newFont(14)
  love.graphics.setFont(font)

  recomputeGKTargets()
end

function love.update(dt)
  if gameState == "shooting" then
    if ball.moving then
      local dx, dy = ball.targetX - ball.x, ball.targetY - ball.y
      local d = math.sqrt(dx*dx + dy*dy)
      if d > 5 then
        ball.x = ball.x + (dx/d)*ball.speed*dt
        ball.y = ball.y + (dy/d)*ball.speed*dt
      else
        ball.moving = false
        checkGoal()
        gameState = "result"
        resultTimer = 1.2
      end
    end

    if goalkeeper.diving then
      local dx, dy = goalkeeper.targetX - goalkeeper.x, goalkeeper.targetY - goalkeeper.y
      if math.abs(dx) > 5 then goalkeeper.x = goalkeeper.x + math.sign(dx)*260*dt end
      if math.abs(dy) > 5 then goalkeeper.y = goalkeeper.y + math.sign(dy)*220*dt end
      if math.abs(dx) <= 5 and math.abs(dy) <= 5 then goalkeeper.diving = false end
    end

    goalkeeper.x = clamp(goalkeeper.x, GOAL_LEFT + GK_MARGIN_X, GOAL_RIGHT - GK_MARGIN_X)
    goalkeeper.y = clamp(goalkeeper.y, GOAL_TOP  + GK_MARGIN_Y, GOAL_BOTTOM - GK_MARGIN_Y)

  elseif gameState == "result" then
    resultTimer = resultTimer - dt
    if resultTimer <= 0 then
      if #shotHistory >= MAX_SHOTS_DISPLAY then
        gameState = "summary"
      else
        resetRound()
      end
    end
  end
end


local function drawHeader()
  love.graphics.setColor(0,0,0,0.7)
  love.graphics.rectangle("fill", 0, 0, screenWidth, 80)
  love.graphics.setColor(1,1,1)

  local rightText = "ESC = Salir | F1 = Debug"
  local rtW = love.graphics.getFont():getWidth(rightText)
  local rtX = screenWidth - rtW - 16
  love.graphics.print(rightText, rtX, 10)

  drawTextShadow("PENALTIES", 20, 10)
  local hint = (gameState=="aiming") and "Haz clic donde quieres disparar el balón" or "Presiona ESPACIO para empezar"
  drawTextShadow(hint, 20, 36)
end

local function drawScoreCircles()
  local r = 12
  local rightText = "ESC = Salir | F1 = Debug"
  local rtW = love.graphics.getFont():getWidth(rightText)
  local rtX = screenWidth - rtW - 16

  local totalW = MAX_SHOTS_DISPLAY*(r*2) + (MAX_SHOTS_DISPLAY-1)*10
  local startX = 20 + love.graphics.getFont():getWidth("PENALTIES") + 20
  if startX + totalW + 16 > rtX then
    startX = rtX - totalW - 16
    if startX < 20 then startX = 20 end
  end

  local y = 22
  for i=1,MAX_SHOTS_DISPLAY do
    local cx = startX + (i-1)*(r*2+10)
    local color = {0.4,0.4,0.4}
    if shotHistory[i]=="goal" then color={0,1,0}
    elseif shotHistory[i]=="save" then color={1,0,0}
    elseif shotHistory[i]=="miss" then color={1,0.5,0} end
    love.graphics.setColor(color)
    love.graphics.circle("fill", cx,y,r)
    love.graphics.setColor(1,1,1,0.9)
    love.graphics.circle("line", cx,y,r)
  end
end

function love.draw()
  love.graphics.draw(images.background, 0, 0, 0,
    screenWidth / images.background:getWidth(),
    screenHeight / images.background:getHeight())

  local gkImage = goalkeeper.diving and images.portero_diving or images.portero
  local gkW, gkH = gkImage:getWidth()*goalkeeper.scale, gkImage:getHeight()*goalkeeper.scale
  love.graphics.draw(gkImage, goalkeeper.x - gkW/2, goalkeeper.y - gkH/2, 0, goalkeeper.scale, goalkeeper.scale)

  local bW, bH = images.balon:getWidth()*ball.scale, images.balon:getHeight()*ball.scale
  local shadowY = ball.y + (bH/2) - 4
  love.graphics.setColor(0,0,0,0.25)
  love.graphics.ellipse("fill", ball.x, shadowY, bW*0.45, bH*0.20)
  love.graphics.setColor(1,1,1,1)

  love.graphics.draw(images.balon, ball.x - bW/2, ball.y - bH/2, 0, ball.scale, ball.scale)

  if gameState == "aiming" then
    local mx,my = love.mouse.getPosition()
    love.graphics.setColor(1,0,0,0.7); love.graphics.setLineWidth(3)
    love.graphics.line(ball.x, ball.y, mx, my)
    love.graphics.circle("fill", mx, my, 8)
    love.graphics.setColor(1,1,1); love.graphics.setLineWidth(1)
  end

  drawHeader()
  drawScoreCircles()

  if gameState == "result" then
    love.graphics.setColor(0,0,0,0.8)
    love.graphics.rectangle("fill", screenWidth/2-120, screenHeight/2-40, 240, 80, 8,8)
    love.graphics.setColor(1,1,1)
    local msg = (lastResult=="goal" and "¡¡GOOOOL!!") or
                (lastResult=="save" and "¡ATAJADO!") or "FUERA"
    drawTextShadow(msg, screenWidth/2 - 60, screenHeight/2 - 20)
  end

  if gameState == "summary" then drawSummaryModal() end

  drawDebugOverlay()
end

function love.keypressed(key)
  if key == "space" and gameState == "menu" then
    gameState = "aiming"
  elseif key == "escape" then
    love.event.quit()
  elseif key == "r" and (gameState == "menu" or gameState == "aiming") then
    score.goals, score.attempts = 0, 0
    shotHistory = {}
  elseif key == "f1" then
    DEBUG = not DEBUG
  end
end

function love.mousepressed(x, y, button)
  if button ~= 1 then return end

  if gameState == "summary" then
    local L = getSummaryLayout()
    if inside(x,y,L.again) then
      score.goals, score.attempts = 0, 0
      shotHistory = {}
      resetRound()
      return
    elseif inside(x,y,L.exit) then
      love.event.quit()
      return
    end
  end

  if gameState == "aiming" then
    if y < ball.y - KICK_MIN_DELTAY then
      ball.targetX, ball.targetY = x, y
      ball.moving = true
      if sound_kick then sound_kick:stop(); sound_kick:play() end

      score.attempts = score.attempts + 1
      local r = math.random(1,5)
      local t = GK_TARGETS[r]
      goalkeeper.targetX, goalkeeper.targetY = t.x, t.y
      goalkeeper.diving = (r ~= 5)

      gameState = "shooting"
    end
  end
end

function checkGoal()
  local ballInGoal = ball.x >= GOAL_LEFT and ball.x <= GOAL_RIGHT
                  and ball.y >= GOAL_TOP  and ball.y <= GOAL_BOTTOM

  local gkRect = getGKRect()

  local bW, bH = images.balon:getWidth()*ball.scale, images.balon:getHeight()*ball.scale
  local ballRect = {
    x = ball.x - (bW*0.40), y = ball.y - (bH*0.40),
    w = bW*0.80,            h = bH*0.80
  }

  local goalkeeperCanSave = ballInGoal and rectsOverlap(
    gkRect.x, gkRect.y, gkRect.w, gkRect.h,
    ballRect.x, ballRect.y, ballRect.w, ballRect.h
  )

  if ballInGoal and not goalkeeperCanSave then
    lastResult = "goal"; score.goals = score.goals + 1
  elseif ballInGoal and goalkeeperCanSave then
    lastResult = "save"
  else
    lastResult = "miss"
  end

  table.insert(shotHistory, lastResult)
  if #shotHistory > MAX_SHOTS_DISPLAY then table.remove(shotHistory, 1) end
end

function resetRound()
  ball.x, ball.y = ball.startX, ball.startY
  ball.moving = false
  goalkeeper.x, goalkeeper.y = GK_START_X, GK_START_Y
  goalkeeper.diving = false
  gameState = "aiming"
end

local function countResults()
  local g,s,m=0,0,0
  for _,r in ipairs(shotHistory) do
    if r=="goal" then g=g+1 elseif r=="save" then s=s+1 else m=m+1 end
  end
  return g,s,m
end

function drawSummaryModal()
  local L = getSummaryLayout()
  love.graphics.setColor(0,0,0,0.6)
  love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)
  love.graphics.setColor(0.1,0.1,0.12,0.96)
  love.graphics.rectangle("fill", L.x, L.y, L.W, L.H, 10, 10)
  love.graphics.setColor(1,1,1,0.15)
  love.graphics.rectangle("line", L.x, L.y, L.W, L.H, 10, 10)

  local g,s,m = countResults()
  local resultText = (g >= 3) and "¡GANASTE!" or "PERDISTE"

  local function centerLine(text, y)
    local tw = love.graphics.getFont():getWidth(text)
    drawTextShadow(text, L.x + (L.W - tw)/2, y)
  end
  centerLine("Resumen de la tanda", L.y + 18)
  centerLine(string.format("Goles: %d   Atajadas: %d   Fuera: %d", g,s,m), L.y + 58)
  centerLine(resultText, L.y + 100)

  drawButtonRect(L.again, "Otra ronda", {0.15, 0.45, 0.20})
  drawButtonRect(L.exit,  "Salir",      {0.55, 0.15, 0.15})
end

function drawDebugOverlay()
  if not DEBUG then return end
  local prev=love.graphics.getFont(); love.graphics.setFont(debugFont)

  love.graphics.setColor(0,1,0,0.65)
  love.graphics.rectangle("line",GOAL_LEFT,GOAL_TOP,GOAL_RIGHT-GOAL_LEFT,GOAL_BOTTOM-GOAL_TOP)

  local gkRect = getGKRect()
  love.graphics.setColor(1,0,0,0.45)
  love.graphics.rectangle("line", gkRect.x, gkRect.y, gkRect.w, gkRect.h)

  love.graphics.setColor(1,1,1)
  local mx,my=love.mouse.getPosition()
  love.graphics.print(string.format("Ball: (%.0f, %.0f)",ball.x,ball.y),16,screenHeight-68)
  love.graphics.print(string.format("GK:   (%.0f, %.0f)",goalkeeper.x,goalkeeper.y),16,screenHeight-50)
  love.graphics.print(string.format("Mouse:(%.0f, %.0f)",mx,my),16,screenHeight-32)

  love.graphics.setFont(prev)
end
