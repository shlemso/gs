-- Author: GS Racing
-- Version: 0.3 (Jules Final)

local requiredSpeed = 110

-- تابع پیش‌زمینه (prepare) برای اجرا پیش از شروع اصلی
function script.prepare(dt)
    -- نمایش سرعت ماشین بازیکن در کنسول اختصاصی
    ac.debug("speed", ac.getCarState(1).speedKmh)
    -- بررسی شرط برای ادامه اجرا
    return ac.getCarState(1).speedKmh > 60
end

-- وضعیت رویداد:
local timePassed = 0
local totalScore = 0
local comboMeter = 1
local comboColor = 0
local highestScore = 0
local dangerouslySlowTimer = 0
local carsState = {}
local wheelsWarningTimeout = 0

-- تابع بروزرسانی (update) برای اجرا در هر فریم
function script.update(dt)
    -- اگر زمان گذشته برابر صفر باشد، پیام "شروع!" نمایش داده می‌شود
    if timePassed == 0 then
        addMessage("بیایید شروع کنیم!", 0)
    end

    -- دریافت وضعیت ماشین بازیکن
    local player = ac.getCarState(1)

    -- اگر میزان دیگرانه‌گری (engineLifeLeft) کمتر از 1 شود
    if player.engineLifeLeft < 1 then
        -- اگر مجموع امتیازات بیشتر از بالاترین امتیاز ثبت شده باشد، بالاترین امتیاز به مقدار صحیح محاسبه می‌شود
        if totalScore > highestScore then
            highestScore = math.floor(totalScore)
            -- ارسال پیام چت به بازی با امتیاز به همراه متن
            ac.sendChatMessage("امتیاز " .. totalScore .. " امتیاز را کسب کرد.")
        end
        -- مجموع امتیازات صفر می‌شود و میزان دیگرانه‌گری به حالت اولیه برگشت می‌شود
        totalScore = 0
        comboMeter = 1
        return
    end

    -- افزایش زمان گذشته با مقدار زمان گذشته از آخرین فریم
    timePassed = timePassed + dt

    -- محاسبه میزان کاهش کمبو به ازای گذشت زمان و سرعت ماشین
    local comboFadingRate = 0.5 * math.lerp(1, 0.1, math.lerpInvSat(player.speedKmh, 80, 200)) + player.wheelsOutside
    comboMeter = math.max(1, comboMeter - dt * comboFadingRate)

    -- Update UI states that don't depend on the main loop
    updateMessages(dt)
    local speedRelative = math.saturate(math.floor(player.speedKmh) / requiredSpeed)
    speedWarning = math.applyLag(speedWarning, speedRelative < 1 and 1 or 0, 0.5, dt)

    -- دریافت وضعیت شبیه‌ساز بازی
    local sim = ac.getSimState()

    -- تعداد ماشین‌ها به تعداد وضعیت ماشین‌ها در آرایه ماشین‌ها افزوده می‌شود
    while sim.carsCount > #carsState do
        carsState[#carsState + 1] = {}
    end

    -- اگر زمان محدودیت هشدار چرخ‌ها (wheelsWarningTimeout) بیشتر از صفر باشد، کاهش می‌یابد
    if wheelsWarningTimeout > 0 then
        wheelsWarningTimeout = wheelsWarningTimeout - dt
    elseif player.wheelsOutside > 0 then
        -- اگر چرخ‌های ماشین خارج از مسیر باشند، پیام هشдар نمایش داده می‌شود
        if wheelsWarningTimeout == 0 then
        end
        addMessage("ماشین خارج از مسیر است", -1)
        wheelsWarningTimeout = 60
    end

    if player.speedKmh < requiredSpeed then
        if dangerouslySlowTimer > 3 then
            if totalScore > highestScore then
                highestScore = math.floor(totalScore)
                ac.sendChatMessage("scored " .. totalScore .. " points.")
            end
            totalScore = 0
            comboMeter = 1
        else
            if dangerouslySlowTimer == 0 then
                addMessage("Газуй Газуй!!!", -1)
            end
        end
        dangerouslySlowTimer = dangerouslySlowTimer + dt
        comboMeter = 1
        return
    else
        dangerouslySlowTimer = 0
    end

    for i = 1, ac.getSimState().carsCount do
        local car = ac.getCarState(i)
        local state = carsState[i]

        if car.pos:closerToThan(player.pos, 10) then
            local drivingAlong = math.dot(car.look, player.look) > 0.2
            if not drivingAlong then
                state.drivingAlong = false

                if not state.nearMiss and car.pos:closerToThan(player.pos, 3) then
                    state.nearMiss = true

                    if car.pos:closerToThan(player.pos, 2.5) then
                        comboMeter = comboMeter + 3
                        addMessage("ШАШКУ ЗАКРЫЛ!!!", 1)
                    else
                        comboMeter = comboMeter + 1
                        addMessage("ЕМАААААА!!!", 0)
                    end
                end
            end

            if car.collidedWith == 0 then
                addMessage("Авария!!!", -1)
                state.collided = true

                if totalScore > highestScore then
                    highestScore = math.floor(totalScore)
                    ac.sendChatMessage("scored " .. totalScore .. " points.")
                end
                totalScore = 0
                comboMeter = 1
            end

            if not state.overtaken and not state.collided and state.drivingAlong then
                local posDir = (car.pos - player.pos):normalize()
                local posDot = math.dot(posDir, car.look)
                state.maxPosDot = math.max(state.maxPosDot, posDot)
                if posDot < -0.5 and state.maxPosDot > 0.5 then
                    totalScore = totalScore + math.ceil(10 * comboMeter)
                    comboMeter = comboMeter + 1
                    comboColor = comboColor + 90
                    addMessage("ШАШКИ МА НЕ??", comboMeter > 20 and 1 or 0)
                    state.overtaken = true
                end
            end
        else
            state.maxPosDot = -1
            state.overtaken = false
            state.collided = false
            state.drivingAlong = true
            state.nearMiss = false
        end
    end

    -- Update Animation States (Correct Position)
    if totalScore > lastTotalScore then
        scoreBrightness = 2
        if totalScore > highestScore then
            newRecordAnimTimer = 5 -- 5 seconds animation
        end
    end
    if comboMeter > lastComboMeter then
        comboBrightness = 2
    end

    if math.floor(comboMeter) > math.floor(lastComboMeter) and comboMeter > 1 then
        local resX, resY = ac.getScreenSize()
        local hubWidth = 400
        -- Approximate position of the combo meter for the particle burst
        local comboPosition = vec2(resX / 2 + hubWidth / 2 - 80, resY - 80)
        for i = 1, math.floor(comboMeter) * 5 do
            local dir = vec2(math.random() - 0.5, math.random() - 0.5)
            glitterCount = glitterCount + 1
            glitter[glitterCount] = {
                type = 'glitter',
                color = rgbm.new(hsv(comboColor, 1, 1):rgb(), 1),
                pos = comboPosition,
                velocity = dir:normalize():scale(0.5 + math.random()),
                life = 0.5 + math.random() * 0.5
            }
        end
    end

    scoreBrightness = math.applyLag(scoreBrightness, 1, 0.85, dt)
    comboBrightness = math.applyLag(comboBrightness, 1, 0.85, dt)
    if newRecordAnimTimer > 0 then
        newRecordAnimTimer = newRecordAnimTimer - dt
    end

    lastTotalScore = totalScore
    lastComboMeter = comboMeter
end

-- UI State
local messages = {}
local glitter = {}
local glitterCount = 0
local speedWarning = 0

-- Animation State
local scoreBrightness = 1
local comboBrightness = 1
local newRecordAnimTimer = 0
local lastTotalScore = 0
local lastComboMeter = 1

function addMessage(text, mood)
    -- Shift existing messages down
    for i = math.min(#messages + 1, 4), 2, -1 do
        messages[i] = messages[i - 1]
    end

    -- Add new message
    messages[1] = {
        text = text,
        mood = mood,
        age = 0,
        alpha = 0, -- Start fully transparent
        xOffset = 200 -- Start off-screen
    }

    -- Remove oldest message if list is too long
    if #messages > 4 then
        table.remove(messages, 5)
    end

    if mood == 1 then -- Positive event
        for i = 1, 80 do -- More particles
            local dir = vec2(math.random() - 0.5, math.random() - 0.5)
            glitterCount = glitterCount + 1
            glitter[glitterCount] = {
                type = 'glitter',
                color = rgbm.new(hsv(math.random() * 360, 1, 1):rgb(), 1),
                pos = vec2(ac.getScreenSize()) / 2, -- Burst from center
                velocity = dir:normalize():scale(1 + math.random() * 2), -- More velocity
                life = 0.8 + math.random()
            }
        end
    elseif mood == -1 then -- Negative event (crash)
        for i = 1, 30 do
            local dir = vec2(math.random() - 0.5, math.random() - 0.5)
            glitterCount = glitterCount + 1
            glitter[glitterCount] = {
                type = 'debris',
                color = rgbm(0.4, 0.4, 0.4, 1),
                pos = vec2(ac.getScreenSize()) / 2, -- Burst from center
                velocity = dir:normalize():scale(math.random() * 2),
                life = 1 + math.random()
            }
        end
    end
end

local function updateMessages(dt)
    comboColor = comboColor + dt * 10 * comboMeter
    if comboColor > 360 then
        comboColor = comboColor - 360
    end

    -- Update messages animation
    for i = 1, #messages do
        local m = messages[i]
        m.age = m.age + dt
        m.xOffset = math.applyLag(m.xOffset, 0, 0.85, dt)

        -- Fade in/out logic
        if m.age < 0.5 then
            -- Fade in
            m.alpha = math.applyLag(m.alpha, 1, 0.8, dt)
        elseif m.age > 3.5 then
            -- Fade out
            m.alpha = math.applyLag(m.alpha, 0, 0.8, dt)
        else
            m.alpha = math.applyLag(m.alpha, 1, 0.8, dt)
        end
    end

    -- Prune old, invisible messages
    for i = #messages, 1, -1 do
        if messages[i].age > 5 and messages[i].alpha < 0.01 then
            table.remove(messages, i)
        end
    end

    for i = glitterCount, 1, -1 do
        local g = glitter[i]
        g.pos:add(g.velocity)
        -- Apply gravity based on type
        if g.type == 'debris' then
            g.velocity.y = g.velocity.y + 0.08 -- Stronger gravity for debris
        else
            g.velocity.y = g.velocity.y + 0.02
        end
        g.life = g.life - dt
        g.color.mult = math.saturate(g.life * 2)
        if g.life < 0 then
            if i < glitterCount then
                glitter[i] = glitter[glitterCount]
            end
            glitterCount = glitterCount - 1
        end
    end
end

local function drawArc(center, radius, startAngle, endAngle, color, thickness, numSegments)
    numSegments = numSegments or 20
    local step = (endAngle - startAngle) / numSegments
    for i = 0, numSegments - 1 do
        local angle1 = startAngle + i * step
        local angle2 = startAngle + (i + 1) * step
        local p1 = center + vec2(math.cos(angle1) * radius, math.sin(angle1) * radius)
        local p2 = center + vec2(math.cos(angle2) * radius, math.sin(angle2) * radius)
        ui.drawLine(p1, p2, color, thickness)
    end
end

function script.drawUI()
    -- Get screen size for positioning
    local resX, resY = ac.getScreenSize()

    -- Define colors
    local colorBg = rgbm(0.1, 0.1, 0.1, 0.7)
    local colorWhite = rgbm(1, 1, 1, 0.9)
    local colorRecord = rgbm(1, 0.8, 0.4, 0.8)
    -- Apply brightness animations
    local animatedColorWhite = colorWhite * scoreBrightness
    local animatedColorCombo = rgbm.new(hsv(comboColor, math.saturate(comboMeter / 10), 1):rgb(), math.saturate(comboMeter / 4)) * comboBrightness

    -- Create a fullscreen, transparent window to act as a canvas
    ui.setNextWindowPos(vec2(0, 0), ui.Cond.Always, vec2(0, 0))
    ui.setNextWindowSize(vec2(resX, resY), ui.Cond.Always)
    ui.beginWindow("GSRacingHub", ui.WindowFlags.NoTitleBar + ui.WindowFlags.NoResize + ui.WindowFlags.NoMove + ui.WindowFlags.NoScrollbar + ui.WindowFlags.NoInputs + ui.WindowFlags.NoBackground)

    -- Hub Background Panel
    local hubWidth = 400
    local hubHeight = 120
    local hubPos = vec2(resX / 2 - hubWidth / 2, resY - hubHeight - 20)
    -- TODO: Check ImGui API for rounded corners. For now, a simple rect.
    ui.drawRectFilled(hubPos, hubPos + vec2(hubWidth, hubHeight), colorBg, 0)

    -- Highest Score (Record)
    ui.pushFont(ui.Font.Default)
    local recordText = "Рекорд: " .. highestScore .. " очков"
    local recordTextSize = ui.calcTextSize(recordText)
    ui.setCursor(hubPos + vec2(hubWidth / 2 - recordTextSize.x / 2, 10))
    ui.textColored(recordText, colorRecord)
    -- New Record Animation
    if newRecordAnimTimer > 0 then
        local animAlpha = (math.sin(newRecordAnimTimer * 4) * 0.5 + 0.5) * math.saturate(newRecordAnimTimer)
        local newRecordText = "Новый рекорд!"
        local newRecordTextSize = ui.calcTextSize(newRecordText)
        ui.setCursor(hubPos + vec2(hubWidth / 2 - newRecordTextSize.x / 2, 35))
        ui.textColored(newRecordText, rgbm(1, 0.9, 0.5, animAlpha))
    end
    ui.popFont()

    -- Total Score
    ui.pushFont(ui.Font.Title)
    local scoreText = totalScore .. " очков"
    local scoreTextSize = ui.calcTextSize(scoreText)
    ui.setCursor(hubPos + vec2(20, hubHeight / 2 - scoreTextSize.y / 2 + 10))
    ui.textColored(scoreText, animatedColorWhite)
    ui.popFont()

    -- Combo Meter
    ui.pushFont(ui.Font.Title)
    local comboText = string.format('%.1fx', comboMeter)
    local comboTextSize = ui.calcTextSize(comboText)
    -- Make font bigger for combo if possible, for now use Title font
    local comboTextPos = hubPos + vec2(hubWidth - comboTextSize.x - 20, hubHeight / 2 - comboTextSize.y / 2 + 10)
    ui.setCursor(comboTextPos)
    ui.textColored(comboText, animatedColorCombo)
    ui.popFont()

    -- Combo Progress Arc
    local arcCenter = comboTextPos + vec2(comboTextSize.x / 2, comboTextSize.y / 2)
    local arcRadius = comboTextSize.y -- Adjust radius as needed
    local startAngle = -math.pi / 2

    -- Background arc
    local colorArcBg = rgbm(0.2, 0.2, 0.2, 0.8)
    drawArc(arcCenter, arcRadius, startAngle, startAngle + 2 * math.pi, colorArcBg, 3)

    -- Progress arc
    if comboMeter > 1 then
        local progress = comboMeter - math.floor(comboMeter)
        local endAngle = startAngle + progress * 2 * math.pi
        drawArc(arcCenter, arcRadius, startAngle, endAngle, animatedColorCombo, 3)
    end

    -- Draw Speed Warning Gauge
    if speedWarning > 0.01 then
        local gaugeAlpha = math.saturate(speedWarning * 2)
        local gaugeCenter = vec2(resX / 2, resY / 2 - 150)
        local gaugeRadius = 60

        -- Text
        local text = "ТОПИ ДО " .. requiredSpeed .. " km/h:"
        local textSize = ui.calcTextSize(text)
        ui.setCursor(gaugeCenter - vec2(textSize.x / 2, textSize.y / 2 + 10))
        ui.textColored(text, rgbm(1,1,1, gaugeAlpha))

        -- Gauge Arc
        local startAngle = math.pi
        local endAngle = math.pi * 2
        local progress = math.saturate(dangerouslySlowTimer / 3)
        local progressAngle = startAngle + (endAngle - startAngle) * progress
        local progressColor = rgbm.new(hsv(60 - progress * 60, 1, 1):rgb(), gaugeAlpha)

        drawArc(gaugeCenter, gaugeRadius, startAngle, endAngle, rgbm(0.2, 0.2, 0.2, 0.8 * gaugeAlpha), 5)
        if progress > 0 then
            drawArc(gaugeCenter, gaugeRadius, startAngle, progressAngle, progressColor, 5)
        end
    end

    -- Draw Messages
    local messageStartPos = hubPos - vec2(0, 10)
    for i = 1, #messages do
        local m = messages[i]
        local textSize = ui.calcTextSize(m.text)
        local panelWidth = textSize.x + 40
        local panelHeight = 30
        local p = messageStartPos - vec2(panelWidth / 2 - m.xOffset, i * (panelHeight + 5))

        -- Background panel
        ui.drawRectFilled(p, p + vec2(panelWidth, panelHeight), rgbm(0.1, 0.1, 0.1, 0.7 * m.alpha), 5)

        -- Mood icon
        local iconColor = (m.mood == 1 and rgbm(0, 1, 0, m.alpha)) or (m.mood == -1 and rgbm(1, 0, 0, m.alpha)) or rgbm(1, 1, 1, 0)
        local iconCenter = p + vec2(15, panelHeight / 2)
        if m.mood == 1 then -- Triangle up
            ui.drawLine(iconCenter + vec2(0, -5), iconCenter + vec2(5, 5), iconColor, 2)
            ui.drawLine(iconCenter + vec2(0, -5), iconCenter + vec2(-5, 5), iconColor, 2)
        elseif m.mood == -1 then -- Cross
            ui.drawLine(iconCenter + vec2(-5, -5), iconCenter + vec2(5, 5), iconColor, 2)
            ui.drawLine(iconCenter + vec2(5, -5), iconCenter + vec2(-5, 5), iconColor, 2)
        end

        -- Text
        ui.setCursor(p + vec2(30, panelHeight / 2 - textSize.y / 2))
        ui.textColored(m.text, rgbm(1, 1, 1, m.alpha))
    end

    -- Draw Glitter
    for i = 1, glitterCount do
        local g = glitter[i]
        if g ~= nil then
            ui.drawLine(g.pos, g.pos + g.velocity * 4, g.color, 2)
        end
    end

    ui.endWindow()
end
