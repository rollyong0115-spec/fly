-- Auto Obby V4 | Studio-only checkpoint QA harness
-- Install as a LocalScript in StarterPlayer > StarterPlayerScripts.
-- Requires your own obby with Checkpoint1 ... Checkpoint125 and leaderstats.Stage.
-- Does not change Stage, award rewards, activate rebirths, or bypass missing checkpoints.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then return end
local player = Players.LocalPlayer
local MAX_STAGE = 125
local MAX_ATTEMPTS = 4
local STREAM_TIMEOUT = 2
local CONFIRM_TIMEOUT = 3
-- Add verified positions from YOUR Studio map for hard-to-stream checkpoints.
local STREAM_HINTS = {} -- example: [104] = Vector3.new(x, y, z)
local delayChoices = {0.5, 1, 2, 3, 4}
local delayIndex = 1
local active, paused, closed = false, false, false
local generation = 0
local connections, logs, cache = {}, {}, {}
local function remember(c) table.insert(connections, c); return c end
local function stageValue()
    local stats = player:FindFirstChild("leaderstats")
    local stage = stats and stats:FindFirstChild("Stage")
    if stage and (stage:IsA("IntValue") or stage:IsA("NumberValue")) then
        return math.floor(stage.Value)
    end
end
local function checkpointNumber(obj)
    if not obj:IsA("BasePart") then return nil end
    local n = tonumber(obj.Name:match("^Checkpoint(%d+)$"))
    if n and n >= 1 and n <= MAX_STAGE then return n end
end
local function index(obj)
    local n = checkpointNumber(obj)
    if n then cache[n] = obj end
end
for _, obj in ipairs(workspace:GetDescendants()) do index(obj) end
remember(workspace.DescendantAdded:Connect(index))
remember(workspace.DescendantRemoving:Connect(function(obj)
    local n = checkpointNumber(obj)
    if n and cache[n] == obj then cache[n] = nil end
end))
local function findCheckpoint(n)
    local obj = cache[n]
    if obj and obj:IsDescendantOf(workspace) and obj.Name == "Checkpoint" .. n then return obj end
    cache[n] = nil
    for _, item in ipairs(workspace:GetDescendants()) do
        if checkpointNumber(item) == n then cache[n] = item; return item end
    end
end
local old = player:WaitForChild("PlayerGui"):FindFirstChild("AutoObbyV4Studio")
if old then old:Destroy() end
local gui = Instance.new("ScreenGui")
gui.Name = "AutoObbyV4Studio"; gui.ResetOnSpawn = false; gui.Parent = player.PlayerGui
local function new(class, parent, props)
    local obj = Instance.new(class)
    for k,v in pairs(props) do obj[k] = v end
    obj.Parent = parent; return obj
end
local purple = Color3.fromRGB(112, 68, 198)
local panel = new("Frame", gui, {Size=UDim2.fromOffset(300, 280), Position=UDim2.new(.5,-150,.5,-140), BackgroundColor3=Color3.fromRGB(24,20,35), BorderSizePixel=0})
new("UICorner",panel,{CornerRadius=UDim.new(0,12)})
local function label(parent, txt, pos, size)
    return new("TextLabel",parent,{Text=txt,Position=pos,Size=size,BackgroundTransparency=1,TextColor3=Color3.fromRGB(245,240,255),Font=Enum.Font.GothamMedium,TextSize=13,TextWrapped=true})
end
local function button(parent, txt, x,y,w,h)
    local b=new("TextButton",parent,{Text=txt,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundColor3=purple,TextColor3=Color3.new(1,1,1),Font=Enum.Font.GothamBold,TextSize=13,AutoButtonColor=true,BorderSizePixel=0})
    new("UICorner",b,{CornerRadius=UDim.new(0,7)}); return b
end
label(panel,"AUTO OBBY V4  |  STUDIO QA",UDim2.fromOffset(8,5),UDim2.fromOffset(220,30))
local mini=button(panel,"−",234,5,28,30)
local close=button(panel,"X",266,5,28,30)
local status=label(panel,"Ready",UDim2.fromOffset(10,42),UDim2.fromOffset(280,24))
local bar=new("Frame",panel,{Position=UDim2.fromOffset(12,72),Size=UDim2.fromOffset(276,7),BackgroundColor3=Color3.fromRGB(52,46,68),BorderSizePixel=0})
new("UICorner",bar,{CornerRadius=UDim.new(1,0)})
local fill=new("Frame",bar,{Size=UDim2.fromScale(0,1),BackgroundColor3=purple,BorderSizePixel=0})
new("UICorner",fill,{CornerRadius=UDim.new(1,0)})
local start=button(panel,"START",12,89,88,35)
local pause=button(panel,"PAUSE",106,89,88,35)
local stop=button(panel,"STOP",200,89,88,35)
local delayBtn=button(panel,"Delay: 0.5s",12,131,134,32)
local copy=button(panel,"VIEW / COPY LOG",152,131,136,32)
local logView=new("TextBox",panel,{Position=UDim2.fromOffset(12,173),Size=UDim2.fromOffset(276,96),BackgroundColor3=Color3.fromRGB(15,13,22),TextColor3=Color3.fromRGB(223,214,244),Font=Enum.Font.Code,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,TextWrapped=true,MultiLine=true,ClearTextOnFocus=false,TextEditable=false,Text="No runs yet.",BorderSizePixel=0})
local open=button(gui,"OBBY V4",12,100,96,36); open.Visible=false
local function log(msg)
    table.insert(logs, os.date("%H:%M:%S").."  "..msg)
    if #logs > 100 then table.remove(logs,1) end
    logView.Text=table.concat(logs,"\n",math.max(1,#logs-4),#logs)
    print("[Obby V4] "..msg)
end
local function update(msg)
    local n=stageValue()
    status.Text=(n and ("Stage "..n.."/"..MAX_STAGE) or "Stage unavailable").." | "..msg
    fill.Size=UDim2.fromScale(math.clamp((n or 0)/MAX_STAGE,0,1),1)
end
local function valid(token) return not closed and active and generation==token end
local function waitReady(token)
    while valid(token) and paused do task.wait(.1) end
    return valid(token)
end
local function sleep(seconds,token)
    local elapsed=0
    while elapsed<seconds do
        if not waitReady(token) then return false end
        elapsed+=task.wait(math.min(.1,seconds-elapsed))
    end
    return valid(token)
end
local function streamNear(pos,token)
    if not workspace.StreamingEnabled or not waitReady(token) then return end
    pcall(function() player:RequestStreamAroundAsync(pos,STREAM_TIMEOUT) end)
end
local function locate(target,token)
    local cp=findCheckpoint(target)
    if cp then return cp end
    log("Checkpoint "..target.." not loaded; requesting streaming")
    if STREAM_HINTS[target] then streamNear(STREAM_HINTS[target],token) end
    cp=findCheckpoint(target); if cp then return cp end
    local prev=findCheckpoint(target-1)
    local older=findCheckpoint(target-2)
    if prev then
        streamNear(prev.Position,token)
        cp=findCheckpoint(target); if cp then return cp end
        if older and older.Parent and prev.Parent then
            local step=prev.Position-older.Position
            if step.Magnitude>0 then
                -- Streaming hints only: never move the character to guessed coordinates.
                for _,scale in ipairs({1,2}) do
                    streamNear(prev.Position+step.Unit*math.min(step.Magnitude*scale,180),token)
                    cp=findCheckpoint(target); if cp then return cp end
                end
            end
        end
    end
    return findCheckpoint(target)
end
local function touchCheckpoint(cp,token)
    if not waitReady(token) then return false end
    local character=player.Character
    local root=character and character:FindFirstChild("HumanoidRootPart")
    local hum=character and character:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health<=0 or not cp:IsDescendantOf(workspace) then return false end
    -- Position directly above the real checkpoint so normal physics/contact can register.
    local height=cp.Size.Y/2+hum.HipHeight+root.Size.Y/2+.3
    root.AssemblyLinearVelocity=Vector3.zero
    root.AssemblyAngularVelocity=Vector3.zero
    character:PivotTo(CFrame.new(cp.Position+Vector3.new(0,height,0)))
    return true
end
local function finish(token,msg)
    if generation~=token or closed then return end
    active=false; paused=false; pause.Text="PAUSE"; start.Text="START"
    update(msg); log(msg)
end
local function run(token)
    if stageValue()==nil then finish(token,"Missing leaderstats.Stage"); return end
    while waitReady(token) do
        local current=stageValue()
        if current==nil then finish(token,"Stage value disappeared"); return end
        if current>=MAX_STAGE then finish(token,"COMPLETE — no rebirth"); return end
        local target=math.max(1,current+1)
        local confirmed=false
        for attempt=1,MAX_ATTEMPTS do
            if not waitReady(token) then return end
            if (stageValue() or -1)>=target then confirmed=true; break end
            update("Checking "..target.." ("..attempt.."/"..MAX_ATTEMPTS..")")
            local cp=locate(target,token)
            if not waitReady(token) then return end
            if cp and touchCheckpoint(cp,token) then
                local elapsed=0
                while elapsed<CONFIRM_TIMEOUT and valid(token) do
                    if (stageValue() or -1)>=target then confirmed=true; break end
                    if not waitReady(token) then return end
                    elapsed+=task.wait(.1)
                end
            else
                log("No usable checkpoint/character for stage "..target)
            end
            if confirmed or (stageValue() or -1)>=target then confirmed=true; break end
            log("Retry needed at "..target.." (attempt "..attempt..")")
            if not sleep(math.min(1.5,.3*attempt),token) then return end
        end
        if not valid(token) then return end
        if not confirmed then finish(token,"Blocked at "..target.."; inspect map, then START"); return end
        log("Confirmed checkpoint "..target.."; Stage="..tostring(stageValue()))
        update("Confirmed")
        if not sleep(delayChoices[delayIndex],token) then return end
    end
end
remember(start.Activated:Connect(function()
    if active or closed then return end
    generation+=1; active=true; paused=false; start.Text="RUNNING"; pause.Text="PAUSE"
    local token=generation
    log("Run started; max 125; no rebirth")
    task.spawn(function()
        local ok,err=pcall(run,token)
        if not ok then finish(token,"Error: "..tostring(err)) end
    end)
end))
remember(pause.Activated:Connect(function()
    if not active then return end
    paused=not paused; pause.Text=paused and "RESUME" or "PAUSE"; update(paused and "Paused" or "Running")
end))
remember(stop.Activated:Connect(function()
    generation+=1; active=false; paused=false; start.Text="START"; pause.Text="PAUSE"; update("Stopped"); log("Stopped by tester")
end))
remember(delayBtn.Activated:Connect(function()
    delayIndex=delayIndex%#delayChoices+1; delayBtn.Text="Delay: "..delayChoices[delayIndex].."s"
end))
remember(copy.Activated:Connect(function()
    -- Roblox has no supported direct clipboard-write API; select/copy manually.
    logView.Text=table.concat(logs,"\n"); logView.TextEditable=true; logView:CaptureFocus()
    logView.CursorPosition=#logView.Text+1; logView.SelectionStart=1
end))
remember(logView.FocusLost:Connect(function() logView.TextEditable=false end))
remember(mini.Activated:Connect(function() panel.Visible=false; open.Visible=true end))
remember(open.Activated:Connect(function() panel.Visible=true; open.Visible=false end))
local function cleanup()
    if closed then return end
    closed=true; active=false; generation+=1
    for _,c in ipairs(connections) do c:Disconnect() end
    table.clear(connections); table.clear(cache)
end
remember(gui.Destroying:Connect(cleanup))
remember(close.Activated:Connect(function() cleanup(); gui:Destroy() end))
update("Ready")
