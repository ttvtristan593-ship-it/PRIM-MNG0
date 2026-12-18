-- MNGO SCRIPT source  |  V50  |  MNGO V48 logic on the Linoria-style MNGO library
-- Game: PRIMAL: Evolved (reads modules under ReplicatedStorage.BadWave)
--
-- [V52]    NEW (built from the game's own client code; live check pending the PRIMAL rejoin):
--          * Misc tab: auto sprint (SetSprint), no fall damage (fall-speed cap below the safe impact
--            speed), anti knockback, no sand blind (BW_SandBlind), auto armor (MoveItem inv->equip,
--            durability %, same piece only, spare on break), anti AFK, FPS cap, rejoin, server hop.
--          * Movement extras: walk on water, auto walk, high jump, dash, instant turn, copy position,
--            freecam teleport (stepped at 22 studs/s, then leaves freecam).
--          * Automation tab: breeding farm (TameStore + TameAction feed/claim/care/follow), auto craft
--            (searchable CraftDefs recipe list, Craft remote).
--          * Fly and Noclip are capped at 24 studs/s (the speed the server accepts without MovePull).
--          * Aim part: Legs, Feet / boots, Hands. Silent aim no longer turns the character when the
--            hook is active (same targeting as the aimbot, camera never moves).
--          * Triggerbot (own FOV ring / range / delay), Desync (fake lag through the physics sender
--            rate), Auto pickup (PickUpItem / PickUpAllNearby).
--          * all hotkeys blank by default.
-- [V51]    * every hotkey (Fly, Noclip, Phase, Freecam, Aimbot, Cycle aim mode) starts blank
--            ('None'); users bind their own. Unload keeps End, the menu key keeps RightShift.
--            A saved config still restores whatever keys it contains.
--          * silent aim: the origin test now accepts any ray that starts on the camera look axis
--            (third-person AimMath.rayStart, and ArrowStick.raycast restarts after skipping cage
--            bars / shot volumes) instead of "within 12 studs of the camera". Checked live by
--            running the game's own AimMath.resolve + ArrowStick.raycast with the hook on:
--            the resolved aim point moved onto the target (see report).
-- [V50]    NOCLIP / PHASE (live-checked on PRIMAL: Evolved 2026-12-17):
--          * the server has a movement speed guard: it fires MovePull {r="speed"} + MoveAsk
--            and snaps you back when you stay above ~24-27 studs/s for a couple of seconds
--            (measured: 16/20/25 studs/s for 4 s -> no pull, 30+ -> pulled within ~2 s).
--            Noclip used to force WalkSpeed 120, so every noclip walk got rubber-banded.
--            Default is now 22 and the slider tops out at 60 (tooltip warns above ~24).
--          * phase used a sphere query that also returned terrain and floor slabs, wrote
--            CanCollide unprotected and was capped at 90 parts. Now: a box column around the
--            body (knees to above the head), terrain skipped, anything whose top is at foot
--            level kept solid (you do not fall through floors), per-part pcall, 160 parts,
--            parts the game re-enables are re-phased, parts restored when you leave.
-- [V49.2]  * silent-aim hook: the hook's own helper calls (UIS:IsMouseButtonPressed ...)
--            overwrote the stored namecall method, so the game's real Raycast /
--            ScreenPointToRay ran under the wrong name ("IsMouseButtonPressed is not a
--            valid member of Workspace"). The hook now captures the method first,
--            restores it with setnamecallmethod before calling the original, and its
--            helpers use plain function references. Layers from older builds are disabled.
--          * ESP cost: 8 ms -> ~2.3 ms per frame (screen cull before any data read, cached
--            box projection, slower reads for far entries, liveness checks 2x/s, cached
--            humanoid / player / registry lookups). Aim target scan has a pivot pre-filter.
-- [V49.1]  FIXES (live-checked on PRIMAL: Evolved 2026-12-17):
--          * creature classes: wild creatures carry Owner='w' (the old check
--            treated any Owner as tamed -> every wild creature was red) and the
--            creature's Rig child model also carries Species (it was registered
--            as a second creature -> two overlapping labels). Now: orange = wild,
--            red = your own tames, purple = other tribes' tames; Rig children
--            are skipped / de-duplicated.
--          * aimbot lag: ESP now renders after the aim camera step (no one-frame
--            lag), target selection runs at 20 Hz, the __namecall hook is a single
--            shared layer with an early exit (re-executing used to stack layers),
--            workspace is no longer re-swept continuously, per-frame property
--            writes only happen on change, visibleTarget() restored.
--          * containers: slot counts/contents are remembered per container with
--            their age. Server only answers ContainerCount within interact reach
--            (~10 studs); contents are captured while a box is open in the
--            inventory UI. Request rate now respects the server limit (2/s).
--          * full bright: re-applied every frame at the end of the render step
--            (the game's LightingController overwrote the one-shot values).
--          * NEW freecam (Movement tab, key P): scriptable camera, wasd/space/ctrl/q/e,
--            hold right mouse to look, speed + shift-boost sliders; the character
--            does not move and the aimbot pauses while it is on.
-- [V49]    Combat tab = full aimbot (mode / target part / smoothness / FOV cone /
--          priority / own-tribe + line-of-sight filters / keybind). ESP tab
--          (was Overlay) groups players, creatures, containers and turrets, each
--          type with its own toggle and colour picker; the Containers tab is
--          merged into it. Movement tab regrouped.
-- [V48-UI] Menu rebuilt on the PRIM-MNG0 library (Window / Tabs / Groupboxes,
--          Toggles / Options, KeyPickers, ColorPickers). The old hand-built
--          GUI, bind capture, accent picker and writefile/readfile preset
--          code are gone: SaveManager owns configs, ThemeManager owns theme.
--          All scanning, ESP, aim, silent-aim hook, movement, container slot
--          and graphics logic is carried over unchanged from V48.
-- [V48]    Rename to MNGO, wild/tamed mutex mode, MinLevel slider, Compact
--          mode, hide '?/?' noise, container label anti-overlap, Graphics page.
-- [V47]    raycast-hook silent aim, bind-conflict fixes, wrapped labels.

--==================================================================
--  SERVICES
--==================================================================
local Players       = game:GetService('Players')
local RunService    = game:GetService('RunService')
local UIS           = game:GetService('UserInputService')
local RS            = game:GetService('ReplicatedStorage')
local player        = Players.LocalPlayer
local playerGui     = player:WaitForChild('PlayerGui')

-- unload a previous run first (its menu, render binds and loops would otherwise stay alive)
local genv = (getgenv and getgenv()) or _G
if type(genv.MNGO_UNLOAD) == 'function' then pcall(genv.MNGO_UNLOAD) end
genv.MNGO_UNLOAD = nil

-- clear previous builds
for _, name in ipairs({
    'MNGOV48','MNGO',
    'PublicVisualsV47','PublicVisualsV46','PublicVisualsV45','PublicVisualsV44','PublicVisualsV43',
    'PublicVisualsV42','PublicVisualsV41','PublicVisualsV40','PublicVisualsV39','PublicVisualsV33',
    'PublicVisualsV32','PublicVisualsV31','PublicVisualsV30','PublicVisualsV29','PublicVisualsV28',
    'PublicVisualsV27','PublicVisualsV26','PublicVisualsV25','PublicVisualsV24','PublicVisualsV23',
    'PublicVisualsV22','PublicVisualsV21','PublicVisualsV20','PublicVisualsV19','PublicVisualsV18',
    'PublicVisualsV15','PublicVisualsV14','PublicVisualsV13','VisualsDashboardV12','VisualsDashboardV11',
    'ContainerDashboard','PublicVisualsV9','PublicVisualsV8','PublicVisualsV7','PublicVisualsV6',
    'PublicVisualsV5','PublicESP_V4','TurretScreenESP','TurretESP_Client',
}) do
    local old = playerGui:FindFirstChild(name)
    if old then old:Destroy() end
end

--==================================================================
--  GAME MODULES (optional)
--==================================================================
local Net, TribeStore, BuildDefs, Interact, CreatureRegistry
pcall(function() Net              = require(RS.BadWave.Shared.Net) end)
pcall(function() TribeStore       = require(RS.BadWave.Client.TribeStore) end)
pcall(function() BuildDefs        = require(RS.BadWave.Shared.BuildDefs) end)
pcall(function() Interact         = require(RS.BadWave.Client.InteractController) end)
pcall(function() CreatureRegistry = require(RS.BadWave.Shared.Registry.Creatures) end)

local F = {}   -- feature entry points (filled in by the V52 feature block)
F.resGroups = {
    { key = 'Metal',     label = 'Metal ore',          types = { 'MetalRock', 'RichMetalRock' },  color = Color3.fromRGB(176, 190, 214) },
    { key = 'Stone',     label = 'Stone',              types = { 'Rock', 'SmallStone', 'RiverRock' }, color = Color3.fromRGB(150, 150, 150) },
    { key = 'Flint',     label = 'Flint',              types = { 'FlintRock' },                   color = Color3.fromRGB(110, 110, 125) },
    { key = 'Obsidian',  label = 'Obsidian',           types = { 'ObsidianRock' },                color = Color3.fromRGB(150, 90, 220) },
    { key = 'Crystal',   label = 'Crystal',            types = { 'CrystalRock' },                 color = Color3.fromRGB(90, 220, 235) },
    { key = 'Oil',       label = 'Oil',                types = { 'OilRock' },                     color = Color3.fromRGB(235, 160, 40) },
    { key = 'Sulfur',    label = 'Sulfur',             types = { 'SulfurRock' },                  color = Color3.fromRGB(240, 225, 70) },
    { key = 'Sap',       label = 'Sap',                types = { 'SapBurl' },                     color = Color3.fromRGB(215, 140, 70) },
    { key = 'Fibre',     label = 'Fibre plants',       types = { 'FiberPlant' },                  color = Color3.fromRGB(150, 220, 110) },
    { key = 'Berries',   label = 'Berry bushes',       types = { 'Bush' },                        color = Color3.fromRGB(220, 80, 110) },
    { key = 'Flowers',   label = 'Flowers',            types = { 'RareFlower', 'SilkFlower' },    color = Color3.fromRGB(240, 130, 220) },
    { key = 'Mushrooms', label = 'Mushrooms',          types = { 'RareMushroom' },                color = Color3.fromRGB(190, 120, 90) },
    { key = 'Cactus',    label = 'Cactus',             types = { 'CactusSmall', 'CactusLarge' },  color = Color3.fromRGB(90, 190, 120) },
    { key = 'Trees',     label = 'Trees',              types = { 'Tree', 'DeadTree', 'BurntTree', 'MangroveTree', 'JoshuaTree' }, color = Color3.fromRGB(110, 170, 80) },
    { key = 'Hives',     label = 'Bee hives',          types = { 'BeeHive' },                     color = Color3.fromRGB(250, 200, 60) },
    { key = 'Pearls',    label = 'Pearls',             types = { 'PearlBed', 'BlackPearlClam' },  color = Color3.fromRGB(235, 235, 245) },
}
F.resGroupOfType = {}
for _, g in ipairs(F.resGroups) do for _, t in ipairs(g.types) do F.resGroupOfType[t] = g end end
do
local CraftDefs
pcall(function() CraftDefs = require(RS.BadWave.Shared.CraftDefs) end)
local recipeByLabel, recipeLabels = {}, {}
local function buildRecipeList()
    table.clear(recipeByLabel); table.clear(recipeLabels)
    if not CraftDefs then return end
    local ok, all = pcall(CraftDefs.recipes)
    if not ok or type(all) ~= 'table' then return end
    local seen = {}
    local rows = {}
    for _, r in pairs(all) do
        if type(r) == 'table' and r.supported and type(r.id) == 'string' then table.insert(rows, r) end
    end
    table.sort(rows, function(a, b) return tostring(a.name) < tostring(b.name) end)
    for _, r in ipairs(rows) do
        local label = tostring(r.name or r.id)
        if seen[label] then label = label .. ' (' .. r.id .. ')' end
        seen[label] = true
        recipeByLabel[label] = r
        table.insert(recipeLabels, label)
    end
end

buildRecipeList()
F.recipeLabels = recipeLabels
F.recipeByLabel = recipeByLabel
end

local function regFor(s)
    if typeof(s) ~= 'string' or not CreatureRegistry then return nil end
    local k = string.lower(s)
    return CreatureRegistry[k] or CreatureRegistry['creature.'..k]
end

--==================================================================
--  EXECUTOR BRIDGES (silent-aim hook only; config files are SaveManager's)
--==================================================================
local exHookMM, exGetNM, exSetNM, exCheckCall
pcall(function()
    local env = getfenv()
    exHookMM     = rawget(env, 'hookmetamethod')
    exSetNM      = rawget(env, 'setnamecallmethod')
    exGetNM      = rawget(env, 'getnamecallmethod')
    exCheckCall  = rawget(env, 'checkcaller')
end)
-- executors that inject globals through the environment metatable (rawget misses them)
pcall(function() exHookMM    = exHookMM    or hookmetamethod end)
pcall(function() exGetNM     = exGetNM     or getnamecallmethod end)
pcall(function() exCheckCall = exCheckCall or checkcaller end)
pcall(function() exSetNM     = exSetNM     or setnamecallmethod end)
-- also check _G for executors that stash tools there
if not exHookMM then pcall(function() exHookMM = rawget(_G, 'hookmetamethod') end) end
if not exGetNM  then pcall(function() exGetNM  = rawget(_G, 'getnamecallmethod') end) end
if not exCheckCall then pcall(function() exCheckCall = rawget(_G, 'checkcaller') end) end

local canHook = exHookMM ~= nil and exGetNM ~= nil

--==================================================================
--  UI LIBRARY (PRIM-MNG0: main / ThemeManager / SaveManager)
--==================================================================
local repo = 'https://raw.githubusercontent.com/ttvtristan593-ship-it/PRIM-MNG0/main/'
local Library      = loadstring(game:HttpGet(repo .. 'main'))()
local ThemeManager = loadstring(game:HttpGet(repo .. 'ThemeManager'))()
local SaveManager  = loadstring(game:HttpGet(repo .. 'SaveManager'))()

local Options = Library.Options
local Toggles = Library.Toggles

genv.MNGO_UNLOAD = function() pcall(function() Library:Unload() end) end
Library.ForceCheckbox = false
Library.ShowToggleFrameInKeybinds = true

--==================================================================
--  DEFAULTS
--==================================================================

-- ESP categories: { category id, menu label, colour key, default colour }.
-- Container ids come from classifyContainer(); turret ids from TurretFragments.
local ContainerCats = {
    { 'Storage',   'Storage',            'c_Storage',  Color3.fromRGB(235,191,105) },
    { 'Troughs',   'Feeding troughs',    'c_Troughs',  Color3.fromRGB(140,210,120) },
    { 'Forges',    'Forges / kilns',     'c_Forges',   Color3.fromRGB(255,140, 60) },
    { 'Smithies',  'Smithies / anvils',  'c_Smithies', Color3.fromRGB(190,190,205) },
    { 'Mortars',   'Mortars',            'c_Mortars',  Color3.fromRGB(170,230,210) },
    { 'Vaults',    'Vaults',             'c_Vaults',   Color3.fromRGB(255,215, 80) },
    { 'Stations',  'Crafting stations',  'c_Stations', Color3.fromRGB(120,170,255) },
    { 'AmmoBoxes', 'Ammo boxes',         'c_AmmoBoxes',Color3.fromRGB(255,120,160) },
    { 'Fuel',      'Fuel / fires',       'c_Fuel',     Color3.fromRGB(255,200,120) },
    { 'Other',     'Other containers',   'container',  Color3.fromRGB(235,191,105) },
}
local TurretCats = {
    { 'AutoTurrets',  'Auto turrets',  'autoturret',  Color3.fromRGB(100,255,140) },
    { 'HeavyTurrets', 'Heavy turrets', 'heavyturret', Color3.fromRGB(255, 80, 80) },
    { 'Ballistas',    'Ballistas',     'ballista',    Color3.fromRGB(255,190, 70) },
    { 'Other',        'Other turrets', 't_Other',     Color3.fromRGB(255,150,200) },
}

-- aimbot dropdown values (shared by the menu and the aim logic)
local AimModeNames       = { 'Silent', 'Lock', 'Snap' }
local AimPartNames       = { 'Head', 'Chest', 'Body center', 'Root', 'Legs', 'Feet / boots', 'Hands', 'Closest to crosshair' }
local MOVE_SPEED_CAP     = 24   -- studs/s: highest sustained speed the server's movement guard accepted (MovePull reason 'speed')
local AimActivationNames = { 'Always', 'Holding fire (LMB)', 'Holding aim (RMB)' }
local AimPriorityNames   = { 'Balanced', 'Closest to crosshair', 'Closest distance', 'Lowest health' }

local Defaults = {
    -- ESP: master switches (per-type Show_ / ShowT_ keys are added below)
    Enabled = true, Players = true, NPCs = true, Creatures = true,
    Containers = true, Turrets = true,
    ShowWild = true, ShowTamed = true, ShowEnemyTames = true,
    ThroughWalls = true, OnlyOnScreen = true, RequireLOS = false,
    HideTribe = false, HideAllies = false,
    Boxes = true, BoxFill = false, HealthBars = true, Outline = true,
    Health = true, Distance = true, Ammo = true, Slots = true, Tribe = true, Owner = false,
    DisplayNames = false, TextUsesCategory = true, Status = true,
    Compact = false,                  -- one-line labels, drops distance/stats clutter
    MinCreatureLevel = 0,             -- hide creatures below this level
    -- Combat / aimbot
    Aim = false,
    AimMode = 'Silent',               -- Silent (hook + yaw) / Lock (smooth camera) / Snap (flick on click)
    AimPart = 'Head',
    AimActivation = 'Always',         -- Lock mode only
    AimPriority = 'Balanced',
    AimSmooth = 35,                   -- Lock mode: 0 = instant, 95 = very slow
    AimFov = 45,                      -- degrees from the crosshair
    AimMaxDistance = 320,             -- studs
    ShowFov = true,
    AimPlayers = true, AimCreatures = true,
    AimWild = true, AimTamed = true, AimSleepersOnly = false,
    AimMinLevel = 0, AimSkipOwnTribe = true, AimVisibleOnly = false,
    AimPrediction = true, AimLeadMs = 50, AimStickiness = 0.4,
    AimTurnBody = true,
    -- Movement
    Fly = false, FlySpeed = 20, Noclip = false, NoclipSpeed = 20,
    -- client / misc
    AutoSprint = false, NoFall = false, AntiKnockback = false, NoSandBlind = false,
    AutoArmor = false, ArmorReplaceAt = 25, ArmorSameOnly = false, ArmorSpare = true,
    AntiAfk = true, FpsCapOn = false, FpsCap = 125,
    -- movement extras
    WalkOnWater = false, AutoWalk = false, HighJump = false, HighJumpHeight = 16,
    Dash = false, DashSpeed = 45, DashTime = 0.18, InstantTurn = false,
    -- automation
    TriggerBot = false, TriggerFov = 3, TriggerRange = 150, TriggerDelay = 60, TriggerInterval = 110, ShowTriggerFov = true,
    Desync = false, DesyncRate = 3, DesyncPauseShooting = true,
    AutoPickup = false, PickupRange = 8,
    BreedFarm = false, BreedRange = 40, BreedFeedBelow = 50, BreedWalk = true, BreedAlerts = true, BreedWarn = true,
    AutoCraft = false, CraftBatch = 1, CraftDelay = 600,
    ResourceEsp = false, ResourceMax = 400, ResourceMarkers = 60,
    AutoFarm = false, FarmRange = 300, FarmUnload = true,
    FarmUseSpots = false, FarmMode = 'Player', FarmSpotRadius = 60, FarmRestWait = 25, FarmPutAway = true,
    MountInstantTurn = false, MountSpeed = false, MountSpeedMult = 1.15,
    RouteOn = false, RouteAmount = 10, RouteDepositAt = 90, RoutePauseRadius = 200, RoutePauseLos = false, RouteResume = 5,
    InvSort = 'type', RouteTravel = 'Walk', RouteCraftMax = false, RouteFleeHp = 0,
    AutoEat = false, EatBelow = 40, AutoDrink = false, DrinkBelow = 40,
    Phase = false, PhaseRadius = 14,
    Freecam = false, FreecamSpeed = 60, FreecamBoost = 4,
    -- Containers
    HideEmpty = false, HideFull = false, Occupancy = true, SlotPoll = true,
    ShowContents = true, ContentLines = 6,
    HideUnknownSlots = false,         -- hide the 'not scanned' line for boxes the server never answered
    -- Graphics INI
    GfxHideGrass = false, GfxHideLeaves = false, GfxHideTrees = false,
    GfxHideRocks = false, GfxHideWater = false,
    GfxNoFog = false, GfxNoShadows = false, GfxFullBright = false, GfxClearWater = false,
    -- Numeric
    TextSize = 14, MaxDistance = 50000, BoxThickness = 1,
    TextOpacity = 100, FillOpacity = 12,
    MaxMarkers = 300, RefreshInterval = 0.1, ScanInterval = 1,
    SlotNear = 16,
}

local DefaultColors = {
    player = Color3.fromRGB(100,195,255),
    npc    = Color3.fromRGB(200,145,255),
    -- Orange: wild creatures.  Red: your own tames.  Purple: other tribes' tames.
    wild   = Color3.fromRGB(255,150, 30),
    tamed  = Color3.fromRGB(255, 40, 40),
    enemy  = Color3.fromRGB(200, 90,255),

    text    = Color3.fromRGB(240,240,250),
    barGood = Color3.fromRGB( 90,255,130),
    barBad  = Color3.fromRGB(255, 70, 70),
    fov     = Color3.fromRGB(190,130,255),
    trig    = Color3.fromRGB(255,210, 80),
}

-- per-type toggles and colours for containers and turrets
local ContainerColorKey, TurretColorKey = {}, {}
for _, c in ipairs(ContainerCats) do
    Defaults['Show_' .. c[1]] = true
    DefaultColors[c[3]] = c[4]
    ContainerColorKey[c[1]] = c[3]
end
for _, c in ipairs(TurretCats) do
    Defaults['ShowT_' .. c[1]] = true
    DefaultColors[c[3]] = c[4]
    TurretColorKey[c[1]] = c[3]
end

--==================================================================
--  STATE
--==================================================================
local C                = table.clone(Defaults)
local Colors           = table.clone(DefaultColors)
local tracked          = {}
local connections      = {}
local running          = true
local flyActive, noclipActive, phaseActive, freecamActive = false, false, false, false
local demoTarget, demoRequested = nil, false
local demoStats = {
    Health=1500, MaxHealth=2000, AmmoCount=240, AmmoCapacity=600,
    AmmoPerShot=4, RangeStuds=80, OccupiedSlots=3, Capacity=6,
    TribeName='Sample data', Enabled=true,
}
local slotState, capCache = {}, {}
local lastAimTarget, lastAimTick = nil, 0
-- forward-declared so UI callbacks can reference them before the graphics
-- module is defined further down
local gfxRefresh, gfxRestoreAll
-- UI labels that the render / diagnostics loops write into (set in the UI build)
local containerStatusLabel, diagLabel, aimStatusLabel, moveStatusLabel

local D = {
    scans=0, frames=0, frameErrors=0, lastError='', errors=0, registered=0,
    drawn=0, demoDrawn=0, rejected={}, entries={},
    slotResolved=0, slotMissing=0, slotNet=0, slotNetAim=0, slotNetOther=0, contCaptured=0,
    slotNetSent=0, slotNetFail=0, slotNetDrop=0, capConfig=0,
    teamHidden=0, allyHidden=0, badObjects=0,
    containerRoot=false, net=Net~=nil, store=TribeStore~=nil,
    creatureHidden=0, phased=0, aimTarget='none',
    hookInstalled=false, containersShown=0, renderMs=0, aimMs=0, hookGameCalls=0,
}

--==================================================================
--  LOGGING AND BASIC HELPERS
--==================================================================
local TextColor = Color3.fromRGB(240, 240, 250)
local Font      = Enum.Font.Gotham
local FontBold  = Enum.Font.GothamBold

local function log(level, message)
    local msg = tostring(message):sub(1, 500)
    local last = D.entries[#D.entries]
    if last and last.level == level and last.message == msg then
        last.count += 1
    else
        table.insert(D.entries, { level=level, message=msg, count=1, time=os.date('%H:%M:%S') })
        if #D.entries > 30 then table.remove(D.entries, 1) end
    end
    if level == 'ERROR' then D.errors += 1 end
end

local function protect(stage, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then log('ERROR', stage..': '..tostring(err)) end
    return ok
end

local function connect(signal, fn)
    local c = signal:Connect(function(...) protect('event', fn, ...) end)
    table.insert(connections, c)
    return c
end

local function new(class, parent, props)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    o.Parent = parent
    return o
end

local function round(o, n)
    new('UICorner', o, { CornerRadius = UDim.new(0, n) })
end

local function frame(parent, props)
    props = props or {}
    props.BorderSizePixel = 0
    return new('Frame', parent, props)
end

local function text(parent, props)
    props = props or {}
    props.Font            = props.Font or Font
    props.TextColor3      = props.TextColor3 or TextColor
    props.TextSize        = props.TextSize or 14
    props.BackgroundTransparency = 1
    props.BorderSizePixel = 0
    props.TextXAlignment  = props.TextXAlignment or Enum.TextXAlignment.Left
    props.TextYAlignment  = props.TextYAlignment or Enum.TextYAlignment.Center
    if props.TextWrapped == nil then props.TextWrapped = true end
    return new('TextLabel', parent, props)
end

--==================================================================
--  DATA READERS
--==================================================================
local summaryByTarget = {}
local ownerNames      = {}
local localIdentity   = { names = {}, tribeId = nil }

local function containerRoot()
    local folder = workspace:FindFirstChild('BadWaveContainers')
    return folder and folder:IsA('Folder') and folder or nil
end

local function isContainer(o)
    if o:GetAttribute('ContainerId') ~= nil or o:GetAttribute('StructId') ~= nil then return true end
    local root = containerRoot()
    return root ~= nil and o.Parent == root
end

local function refreshSummaries()
    table.clear(summaryByTarget)
    local folder = playerGui:FindFirstChild('ContainerSummaries')
    if not folder then return end
    for _, record in ipairs(folder:GetChildren()) do
        local ref = record:FindFirstChild('Target')
        if ref and ref:IsA('ObjectValue') and ref.Value then
            summaryByTarget[ref.Value] = record
        end
    end
end

local function refreshOwnerNames()
    table.clear(ownerNames)
    for _, p in ipairs(Players:GetPlayers()) do
        local o = p:GetAttribute('BW_Owner')
        if typeof(o) == 'string' then
            local id = o:match('^t:(%d+)$')
            if id then ownerNames[tonumber(id)] = p.Name end
        end
    end
end

local function refreshLocalIdentity()
    table.clear(localIdentity.names)
    localIdentity.tribeId = player:GetAttribute('BW_TribeId')
    local n = player:GetAttribute('SurvivorName')
    if typeof(n) == 'string' and n ~= '' then
        localIdentity.names[string.lower(n)] = true
    end
    localIdentity.names[string.lower(player.Name)] = true
end

local function stat(o, key)
    if o == demoTarget then return demoStats[key] end
    local record = summaryByTarget[o]
    local v = record and record:GetAttribute(key)
    if v ~= nil then return v end
    return o:GetAttribute(key)
end

local function statAny(o, keys)
    for _, k in ipairs(keys) do
        local v = stat(o, k)
        if v ~= nil then return v end
    end
end

local function tribeNameFor(id)
    if typeof(id) ~= 'number' then return nil end
    local bw = RS:FindFirstChild('BadWave')
    local tn = bw and bw:FindFirstChild('TribeNames')
    if not tn then return nil end
    local v = tn:GetAttribute('t'..tostring(id))
    if typeof(v) == 'string' and v ~= '' then return v end
end

local function ownerTribeId(o)
    local owner = stat(o, 'Owner')
    if typeof(owner) == 'string' then
        local id = owner:match('^t:(%d+)$')
        if id then return tonumber(id) end
    end
end

local function computeOwnOrTribal(o, data)
    local owner = stat(o, 'Owner')
    if TribeStore then
        local ok, res = pcall(TribeStore.isMine, owner)
        if ok and res == true then return true end
    end
    local id = ownerTribeId(o)
    if id and localIdentity.tribeId and id == localIdentity.tribeId then return true end
    local placer = stat(o, 'PlacedBy')
    if typeof(placer) == 'string' and localIdentity.names[string.lower(placer)] then return true end
    if data and data.player == player then return true end
    return false
end

local function isOwnOrTribal(o, data)
    local now = os.clock()
    if data and data.ownAt and now - data.ownAt < 0.5 then return data.own == true end
    local ok, result = pcall(computeOwnOrTribal, o, data)
    if data then
        data.ownAt = now
        data.own = (ok and result) or false
    end
    return ok and result
end

local function isAlly(o, data)
    local now = os.clock()
    if data and data.allyAt and now - data.allyAt < 0.5 then return data.ally == true end
    local ok, result = pcall(function()
        local id = ownerTribeId(o)
        if not id or not TribeStore then return false end
        local st = TribeStore.state()
        for _, a in ipairs(st.tribe and st.tribe.alliances or {}) do
            if a.id == id then return true end
        end
        return false
    end)
    if data then
        data.allyAt = now
        data.ally = (ok and result) or false
    end
    return ok and result
end

-- Creature ownership.  Checked live 2026-12-17: wild creatures carry Owner='w';
-- tames carry Owner='t:<tribeId>' or 'p:<userId>' (plus OwnerName).  The old test
-- "any Owner attribute = tamed" made every wild creature look tamed.
local WildOwner = { w = true, wild = true }
local ownerMineCache = {}

local function ownerKeyIsMine(ownerKey)
    local now = os.clock()
    local hit = ownerMineCache[ownerKey]
    if hit and now - hit.at < 1 then return hit.v end
    local mine = false
    if TribeStore then
        local ok, res = pcall(TribeStore.isMine, ownerKey)
        if ok and res == true then mine = true end
    end
    if not mine then
        local my = player:GetAttribute('BW_Owner')
        if typeof(my) == 'string' and my == ownerKey then
            mine = true
        elseif ownerKey == 'p:' .. tostring(player.UserId) then
            mine = true
        elseif localIdentity.tribeId ~= nil and ownerKey == 't:' .. tostring(localIdentity.tribeId) then
            mine = true
        end
    end
    ownerMineCache[ownerKey] = { v = mine, at = now }
    return mine
end

-- 'wild' | 'own' (you or your tribe) | 'enemy' (someone else's tame)
local function creatureClass(o)
    local owner = o:GetAttribute('Owner')
    if typeof(owner) ~= 'string' or owner == '' or WildOwner[string.lower(owner)] then
        return 'wild'
    end
    return ownerKeyIsMine(owner) and 'own' or 'enemy'
end

local function creatureIsOwnTribe(o)
    return creatureClass(o) == 'own'
end

local function classTag(class)
    if class == 'own' then return 'OWN TAME' end
    if class == 'enemy' then return 'ENEMY TAME' end
    return 'WILD'
end

local function classColor(class)
    if class == 'own' then return Colors.tamed end
    if class == 'enemy' then return Colors.enemy end
    return Colors.wild
end

local function isSleeper(o)
    local st = o:GetAttribute('State')
    if typeof(st) ~= 'string' then return false end
    local s = string.lower(st)
    return string.find(s, 'sleep',  1, true) ~= nil
        or string.find(s, 'unconsc',1, true) ~= nil
        or string.find(s, 'torpor', 1, true) ~= nil
        or string.find(s, 'knock',  1, true) ~= nil
end

local function number(v)
    return typeof(v) == 'number' and v == v and v >= 0 and v < math.huge
        and string.format('%.0f', v) or '?'
end

local function configCapacity(structId)
    if not BuildDefs or typeof(structId) ~= 'string' then return nil end
    local cached = capCache[structId]
    if cached ~= nil then return cached or nil end
    local ok, def = pcall(function()
        local d = BuildDefs
        for part in string.gmatch(structId, '[^%.]+') do d = d and d[part] end
        return d
    end)
    local found = nil
    if ok and type(def) == 'table' then
        for _, k in ipairs({ 'Slots','Capacity','SlotCount','MaxItems' }) do
            if type(def[k]) == 'number' and def[k] > 0 then found = def[k]; break end
        end
        if not found then
            for _, sub in ipairs({ 'Storage','Inventory','Container' }) do
                local t = def[sub]
                if type(t) == 'table' then
                    for _, k in ipairs({ 'Slots','Capacity' }) do
                        if type(t[k]) == 'number' and t[k] > 0 then found = t[k]; break end
                    end
                end
            end
        end
    end
    capCache[structId] = found or false
    if found then D.capConfig += 1 end
    return found
end

--==================================================================
--  CONTAINER MEMORY
--  What the client can really learn about a container (checked live 2026-12-17):
--   * ContainerCount(id) -> ContainerCountSync{id,used,slots}. The server only
--     answers while you are inside interact reach (~10 studs); farther requests
--     get no reply at all.
--   * Item contents exist on the client only while a container is open in the
--     inventory UI: InventoryUI.snapshot().ext = { id, struct, kind, size,
--     entries = { {s=slot, i=itemId, q=qty}, ... } }.
--  Both are remembered per container id; the ESP shows the last seen state and
--  how old it is.
--==================================================================
local ItemDefs, InventoryUI
pcall(function() ItemDefs    = require(RS.BadWave.Shared.ItemDefs) end)
pcall(function() InventoryUI = require(RS.BadWave.Client.InventoryUI) end)

local contMem     = {}   -- [containerId] = { used, slots, countAt, items, itemsAt, title }
local capByStruct = {}   -- [structId] = slot count learned from the server / open UI
local idIndex     = {}   -- [containerId] = tracked container instance
local lookId, lookAt = nil, 0

local function fmtAge(s)
    if s < 90   then return string.format('%ds', math.floor(s)) end
    if s < 5400 then return string.format('%dm', math.floor(s / 60)) end
    return string.format('%dh', math.floor(s / 3600))
end

local function resolveSlots(o)
    local id = stat(o, 'ContainerId')
    local mem = typeof(id) == 'number' and contMem[id] or nil
    if mem and mem.used then
        D.slotNet += 1
        return mem.used, mem.slots, 'server', os.clock() - mem.countAt
    end
    local struct = stat(o, 'StructId')
    local cap = (typeof(struct) == 'string') and (capByStruct[struct] or configCapacity(struct)) or nil
    return nil, cap, cap and 'config' or nil, nil
end

local function itemName(itemId)
    if ItemDefs then
        local ok, def = pcall(ItemDefs.get, itemId)
        if ok and type(def) == 'table' and type(def.name) == 'string' then return def.name end
    end
    return tostring(itemId)
end

local function containerPos(o)
    local ok, cf = pcall(o.GetPivot, o)
    if ok and cf then return cf.Position end
end

-- which tracked container is the one currently open in the inventory UI?
local function findContainerForExt(ext)
    local struct = ext.struct
    if typeof(struct) == 'string' then
        -- 1. what the crosshair was on right before the UI opened
        local lo = lookId and idIndex[lookId]
        if lo and lo.Parent and os.clock() - lookAt < 8 and lo:GetAttribute('StructId') == struct then
            return lookId
        end
        -- 2. nearest container of that struct type inside interact reach
        local char = player.Character
        local root = char and char:FindFirstChild('HumanoidRootPart')
        if root then
            local bestId, bestD = nil, 18
            for id, o in pairs(idIndex) do
                if o.Parent and o:GetAttribute('StructId') == struct then
                    local pos = containerPos(o)
                    if pos then
                        local dd = (pos - root.Position).Magnitude
                        if dd < bestD then bestId, bestD = id, dd end
                    end
                end
            end
            if bestId then return bestId end
        end
    end
    -- 3. the id the UI itself reports
    if typeof(ext.id) == 'number' and idIndex[ext.id] and idIndex[ext.id].Parent then return ext.id end
end

local function captureOpenContainer()
    if not InventoryUI then return end
    local okO, isOpen = pcall(InventoryUI.isOpen)
    if not okO or not isOpen then
        -- remember what the crosshair is on so the next open can be attributed
        if Interact then
            local ok, t = pcall(function() return Interact.getTarget() end)
            if ok and type(t) == 'table' and typeof(t.id) == 'number' and idIndex[t.id] then
                lookId, lookAt = t.id, os.clock()
            end
        end
        return
    end
    local okS, snap = pcall(InventoryUI.snapshot)
    if not okS or type(snap) ~= 'table' or type(snap.ext) ~= 'table' then return end
    local ext = snap.ext
    if type(ext.entries) ~= 'table' then return end
    local id = findContainerForExt(ext)
    if not id then return end
    local tally, used = {}, 0
    for _, e in pairs(ext.entries) do
        if type(e) == 'table' and e.i ~= nil then
            used += 1
            local q = type(e.q) == 'number' and e.q or 1
            tally[e.i] = (tally[e.i] or 0) + q
        end
    end
    local items = {}
    for itemId, q in pairs(tally) do
        table.insert(items, { name = itemName(itemId), q = q })
    end
    table.sort(items, function(a, b)
        if a.q ~= b.q then return a.q > b.q end
        return a.name < b.name
    end)
    local now = os.clock()
    local mem = contMem[id] or {}
    mem.items, mem.itemsAt = items, now
    if type(ext.size) == 'number' and ext.size > 0 then
        mem.used, mem.slots, mem.countAt = used, ext.size, now
        if typeof(ext.struct) == 'string' then capByStruct[ext.struct] = ext.size end
    end
    contMem[id] = mem
    D.contCaptured += 1
end

-- ContainerCount is rate limited server side (2/s, burst 4) and only answered
-- inside interact reach, so: one request at a time, nearest first, only boxes in
-- reach, with backoff for boxes that never answer.
local sendTokens, tokenAt = 2, os.clock()
local function pollSlots()
    if not Net or not C.SlotPoll or not C.Slots then return end
    local now = os.clock()
    sendTokens = math.min(2, sendTokens + (now - tokenAt) * 1.5)
    tokenAt = now
    local char = player.Character
    local root = char and char:FindFirstChild('HumanoidRootPart')
    if not root then return end
    local origin = root.Position
    local bestId, bestScore
    for id, o in pairs(idIndex) do
        if not o.Parent then
            idIndex[id] = nil
        else
            local st = slotState[id]
            if st and st.sentAt and now - st.sentAt >= 1.2 then
                st.fails = (st.fails or 0) + 1
                st.cool  = now + math.min(20, 3 + st.fails * 3)
                st.sentAt = nil
                D.slotNetDrop += 1
            end
            local mem = contMem[id]
            local stale = not (mem and mem.countAt and now - mem.countAt < 2)
            if stale and not (st and st.sentAt) and not (st and st.cool and now < st.cool) then
                local pos = containerPos(o)
                if pos then
                    local dist = (origin - pos).Magnitude
                    if dist <= C.SlotNear then
                        local score = dist - ((id == lookId and now - lookAt < 2) and 1000 or 0)
                        if not bestScore or score < bestScore then bestId, bestScore = id, score end
                    end
                end
            end
        end
    end
    if bestId and sendTokens >= 1 then
        sendTokens -= 1
        local st = slotState[bestId] or {}
        st.sentAt = now
        slotState[bestId] = st
        local ok = pcall(function() Net.fire('ContainerCount', bestId) end)
        if ok then D.slotNetSent += 1 else D.slotNetFail += 1 end
    end
end

local function readRaw(o, data)
    if data.kind == 'turret' or data.kind == 'container' then
        data.hp            = statAny(o, { 'Health','HP','CurrentHealth','Hp' })
        data.maxhp         = statAny(o, { 'MaxHealth','MaxHP','HealthMax','MaxHp' })
        data.ammo          = statAny(o, { 'AmmoCount','Ammo' })
        data.ammoCapacity  = statAny(o, { 'AmmoCapacity','MaxAmmo' })
        data.ammoPerShot   = stat(o, 'AmmoPerShot')
        data.range         = stat(o, 'RangeStuds')
        data.containerId   = stat(o, 'ContainerId')
        local now = os.clock()
        if typeof(data.containerId) == 'number' and data.kind == 'container' then
            idIndex[data.containerId] = o
        end
        if not data.slotsAt or now - data.slotsAt >= 0.25 then
            data.slotsAt = now
            local occ, cap, src, age = resolveSlots(o)
            data.slots = occ; data.capacity = cap; data.slotSource = src; data.slotAge = age
            local mem = typeof(data.containerId) == 'number' and contMem[data.containerId] or nil
            data.items = mem and mem.items or nil
            data.itemsAge = (mem and mem.itemsAt) and (now - mem.itemsAt) or nil
            if src == 'server' then D.slotResolved += 1
            elseif data.kind == 'container' then D.slotMissing += 1 end
            data.stationStatus   = stat(o, 'StationStatus')
            data.stationProgress = stat(o, 'StationProgress')
            data.fuelSeconds     = stat(o, 'FuelSeconds')
        end
        data.owner   = stat(o, 'PlacedBy') or stat(o, 'Owner')
        data.ownerId = ownerTribeId(o)
        local title  = stat(o, 'Title')
        if typeof(title) == 'string' and title ~= '' then data.name = title end
        data.enabled = stat(o, 'Enabled')
        if data.ownerId then
            data.tribe = tribeNameFor(data.ownerId) or ownerNames[data.ownerId] or ('#'..data.ownerId)
        end
        data.visual = (data.art and o:FindFirstChild(data.art, true)) or o
    elseif data.kind == 'creature' then
        local sp = o:GetAttribute('Species')
        if data.regSp ~= sp then data.regSp = sp; data.reg = regFor(sp) or false end
        local reg = data.reg or nil
        data.level    = o:GetAttribute('Level')
        data.state    = o:GetAttribute('State')
        data.torpor   = o:GetAttribute('Torpor')
        data.temper   = reg and reg.temperament or nil
        data.diet     = reg and reg.diet or nil
        data.tameable = reg and reg.tameable == 'Yes' or false
        data.class    = creatureClass(o)
        data.owner    = o:GetAttribute('OwnerName')
        data.tameName = o:GetAttribute('TameName')
        data.visual   = o
        if data.hum == nil then data.hum = o:FindFirstChildOfClass('Humanoid') or false end
        local h = data.hum or nil
        if h then data.hp = h.Health; data.maxhp = h.MaxHealth end
    else
        if data.hum == nil or (data.hum and not data.hum.Parent) then data.hum = o:FindFirstChildOfClass('Humanoid') or false end
        local h = data.hum or nil
        data.hp = h and h.Health
        data.maxhp = h and h.MaxHealth
        if data.pl == nil then data.pl = Players:GetPlayerFromCharacter(o) or false end
        local p = data.pl or nil
        data.kind   = p and 'player' or 'npc'
        data.player = p
        data.name   = p and p.Name or o.Name
        local tid   = (p or o):GetAttribute('BW_TribeId')
        if typeof(tid) == 'number' then data.tribe = tribeNameFor(tid) end
        if not data.tribe then data.tribe = (p or o):GetAttribute('BW_TribeName') end
        data.visual = o
    end
end

local function read(o, data)
    local ok, err = pcall(readRaw, o, data)
    if not ok then
        D.badObjects += 1
        log('ERROR', 'read: '..tostring(err))
    end
end

local function colorFor(kind, category)
    if kind == 'player'   then return Colors.player end
    if kind == 'npc'      then return Colors.npc end
    if kind == 'creature' then return Colors.wild end  -- recoloured per class every frame
    if kind == 'turret'   then return Colors[TurretColorKey[category] or 't_Other'] end
    return Colors[ContainerColorKey[category] or 'container']
end

--==================================================================
--  OVERLAY SKELETON (ESP labels, boxes, status line, FOV ring)
--  The menu itself is the library window built further down.
--==================================================================
local GUI = new('ScreenGui', playerGui, {
    Name = 'MNGO',
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

local teardown -- assigned near the end, once everything it undoes exists
GUI.Destroying:Connect(function()
    if teardown then teardown() else running = false end
end)

local overlay = frame(GUI, {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1,
})

local statusHolder = frame(overlay, {
    Position = UDim2.fromOffset(14, 12), Size = UDim2.fromOffset(620, 22),
    BackgroundTransparency = 1, ZIndex = 3,
})
local status = text(statusHolder, {
    Size = UDim2.fromScale(1, 1),
    TextColor3 = Colors.fov,
    TextStrokeTransparency = 0.3,
    TextStrokeColor3 = Color3.new(0, 0, 0),
    TextSize = 13, Font = FontBold,
    Text = 'MNGO  //  V49.1  //  initializing',
    TextWrapped = false,
})

local fovRing = frame(overlay, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position    = UDim2.fromScale(0.5, 0.5),
    Size        = UDim2.fromOffset(200, 200),
    BackgroundTransparency = 1,
    Visible = false, ZIndex = 1,
})
round(fovRing, 9999)
local fovStroke = new('UIStroke', fovRing, { Thickness = 1, Color = Colors.fov })
local trigRing = frame(overlay, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position    = UDim2.fromScale(0.5, 0.5),
    Size        = UDim2.fromOffset(40, 40),
    BackgroundTransparency = 1,
    Visible = false, ZIndex = 1,
})
round(trigRing, 9999)
local trigStroke = new('UIStroke', trigRing, { Thickness = 1, Color = Colors.trig })


--==================================================================
--  MENU (library window)
--  Every setting keeps its V48 key: the element index IS the key in C /
--  Colors, and OnChanged writes the element value back into C / Colors.
--  SaveManager serialises the elements, so configs persist all of it.
--==================================================================
local Window = Library:CreateWindow({
    Title = 'MNGO',
    Footer = 'V52  //  PRIMAL: Evolved',
    Icon = (function()
        -- window logo: the MNG0 Club badge, written to the executor workspace once and loaded as a custom asset
        local LOGO = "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"
        local ok, res = pcall(function()
            local wf, gc = writefile, getcustomasset or getsynasset
            if type(wf) ~= 'function' or type(gc) ~= 'function' or type(isfile) ~= 'function' then return nil end
            if type(isfolder) == 'function' and not isfolder('MNGO') then makefolder('MNGO') end
            local path = 'MNGO/mng0_logo_v1.png'
            if not isfile(path) then
                local map = {}
                local alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
                for i = 1, 64 do map[alphabet:byte(i)] = i - 1 end
                local out, n = {}, 0
                local acc, bits = 0, 0
                for i = 1, #LOGO do
                    local v = map[LOGO:byte(i)]
                    if v then
                        acc = acc * 64 + v
                        bits += 6
                        if bits >= 8 then
                            bits -= 8
                            local byte = math.floor(acc / 2 ^ bits)
                            acc -= byte * 2 ^ bits
                            n += 1
                            out[n] = string.char(byte)
                        end
                    end
                end
                wf(path, table.concat(out))
            end
            return gc(path)
        end)
        if ok and type(res) == 'string' and res ~= '' then return res end
        return nil
    end)() or 95816097006870,
    NotifySide = 'Right',
    ShowCustomCursor = true,
})

local Tabs = {
    ESP          = Window:AddTab('ESP',        'eye'),
    Combat       = Window:AddTab('Combat',     'crosshair'),
    Movement     = Window:AddTab('Movement',   'move'),
    Misc         = Window:AddTab('Misc',       'wrench'),
    Automation   = Window:AddTab('Automation', 'bot'),
    Graphics     = Window:AddTab('Graphics',   'monitor'),
    Config       = Window:AddTab('Config',     'sliders-horizontal'),
    ['UI Settings'] = Window:AddTab('UI Settings', 'settings'),
}

-- gfx toggles can fire several times in a row (config load, reset); run the
-- sweep / reapply once per frame batch instead of once per toggle
local gfxQueued = false
local function queueGfx()
    if gfxQueued then return end
    gfxQueued = true
    task.defer(function()
        gfxQueued = false
        if running and gfxRefresh then protect('gfxRefresh', gfxRefresh) end
    end)
end

local function addToggle(box, key, label, tooltip, onChange)
    local t = box:AddToggle(key, { Text = label, Default = Defaults[key], Tooltip = tooltip })
    t:OnChanged(function()
        C[key] = Toggles[key].Value
        if onChange then onChange() end
    end)
    return t
end

local function addSlider(box, key, label, min, max, rounding, suffix, tooltip)
    box:AddSlider(key, {
        Text = label, Default = Defaults[key],
        Min = min, Max = max, Rounding = rounding,
        Suffix = suffix or '', Tooltip = tooltip,
    })
    Options[key]:OnChanged(function()
        local v = Options[key].Value
        if rounding == 0 then v = math.floor(v + 0.5) end
        C[key] = v
    end)
end

-- single-select dropdown whose string value is mirrored into C[key]
local function addDropdown(box, key, label, values, tooltip)
    box:AddDropdown(key, {
        Values = values, Default = table.find(values, Defaults[key]) or 1,
        Multi = false, Text = label, Tooltip = tooltip,
    })
    Options[key]:OnChanged(function()
        C[key] = Options[key].Value
    end)
end

-- attaches a colour picker (index 'Col_<key>') to a toggle or label; the
-- picker value is written into the Colors table the renderer already reads
local function addColor(owner, key, title)
    local idx = 'Col_' .. key
    owner:AddColorPicker(idx, { Default = DefaultColors[key], Title = title })
    Options[idx]:OnChanged(function()
        Colors[key] = Options[idx].Value
        if key == 'fov' then fovStroke.Color = Colors.fov end
        if key == 'trig' then trigStroke.Color = Colors.trig end
    end)
end

-- keybind that drives its parent toggle (replaces the old bind capture rows)
local function addToggleKey(toggle, idx, default, label)
    toggle:AddKeyPicker(idx, {
        Default = default, SyncToggleState = true, Mode = 'Toggle', Text = label,
    })
end

-- every hotkey starts blank ('None'); the user binds their own. Unload keeps End.
local HotkeyDefaults = {
    FlyKey    = { 'None',   'Toggle' },
    PhaseKey  = { 'None',   'Toggle' },
    FreecamKey= { 'None',   'Toggle' },
    NoclipKey = { 'None',   'Toggle' },
    AimKey    = { 'None',   'Toggle' },
    AimModeKey= { 'None',   'Press'  },
    AutoWalkKey   = { 'None', 'Toggle' },
    HighJumpKey   = { 'None', 'Toggle' },
    InstantTurnKey= { 'None', 'Toggle' },
    DashKey       = { 'None', 'Press'  },
    CopyPosKey    = { 'None', 'Press'  },
    FreecamTpKey  = { 'None', 'Press'  },
    RejoinKey     = { 'None', 'Press'  },
    HopKey        = { 'None', 'Press'  },
    TriggerKey    = { 'None', 'Toggle' },
    DesyncKey     = { 'None', 'Toggle' },
    PickupKey     = { 'None', 'Toggle' },
    RouteKey      = { 'None', 'Toggle' },
    MountTurnKey  = { 'None', 'Toggle' },
    MountSpeedKey = { 'None', 'Toggle' },
    FarmKey       = { 'None', 'Toggle' },
    ResourceKey   = { 'None', 'Toggle' },
    SpotKey       = { 'None', 'Press'  },
    UnloadKey = { 'End', 'Press'  },
}

--------------------------------------------------------------------
-- ESP  (grouped by kind; every type has its own toggle and colour picker)
--------------------------------------------------------------------
do
    -- left column: what is drawn
    local espGeneral = Tabs.ESP:AddLeftGroupbox('General')
    addToggle(espGeneral, 'Enabled', 'Enable ESP')
    addToggle(espGeneral, 'Compact', 'Compact labels', 'one-line labels, drops distance / stats clutter')
    addToggle(espGeneral, 'Status',  'Status bar (top left)')

    local espPeople = Tabs.ESP:AddLeftGroupbox('Players & NPCs')
    addColor(addToggle(espPeople, 'Players', 'Players'), 'player', 'Player colour')
    addColor(addToggle(espPeople, 'NPCs',    'NPCs'),    'npc',    'NPC colour')

    local espCreatures = Tabs.ESP:AddLeftGroupbox('Creatures')
    addToggle(espCreatures, 'Creatures', 'Creatures (master)', 'off hides every creature, wild and tamed')
    addColor(addToggle(espCreatures, 'ShowWild',  'Wild creatures (orange)',  'creatures with no owner'), 'wild', 'Wild creature colour')
    addColor(addToggle(espCreatures, 'ShowTamed', 'Your tames (red)', 'tames owned by you or your tribe'), 'tamed', 'Own tame colour')
    addColor(addToggle(espCreatures, 'ShowEnemyTames', "Other tribes' tames (purple)", 'tames owned by someone else'), 'enemy', 'Enemy tame colour')
    addSlider(espCreatures, 'MinCreatureLevel', 'Minimum level', 0, 300, 0, '', 'hide creatures below this level')

    local espContainers = Tabs.ESP:AddLeftGroupbox('Containers')
    addToggle(espContainers, 'Containers', 'Containers (master)', 'off hides every container type below')
    for _, c in ipairs(ContainerCats) do
        addColor(addToggle(espContainers, 'Show_' .. c[1], c[2]), c[3], c[2] .. ' colour')
    end
    espContainers:AddDivider()
    addToggle(espContainers, 'HideEmpty',        'Hide empty containers')
    addToggle(espContainers, 'HideFull',         'Hide full containers')
    addToggle(espContainers, 'HideUnknownSlots', 'Hide never-scanned boxes line', "hides the 'not scanned' line for boxes the server has not answered yet")
    addToggle(espContainers, 'ShowContents', 'Show contents', 'item list, captured while a box is open in your inventory')
    addSlider(espContainers, 'ContentLines', 'Content lines', 1, 15, 0, '', 'how many item lines to show per box')

    local espTurrets = Tabs.ESP:AddLeftGroupbox('Turrets')
    addToggle(espTurrets, 'Turrets', 'Turrets (master)', 'off hides every turret type below')
    for _, c in ipairs(TurretCats) do
        addColor(addToggle(espTurrets, 'ShowT_' .. c[1], c[2]), c[3], c[2] .. ' colour')
    end

    -- right column: how it is drawn
    local espFilters = Tabs.ESP:AddRightGroupbox('Team filters')
    addToggle(espFilters, 'HideTribe',  'Hide own tribe')
    addToggle(espFilters, 'HideAllies', 'Hide allied tribes')

    local espRender = Tabs.ESP:AddRightGroupbox('Rendering')
    addToggle(espRender, 'ThroughWalls', 'Through walls')
    addToggle(espRender, 'RequireLOS',   'Require line of sight', 'only applies while Through walls is off')
    addToggle(espRender, 'OnlyOnScreen', 'Only when on screen')
    addToggle(espRender, 'Boxes',        'Corner boxes')
    addToggle(espRender, 'BoxFill',      'Box fill')
    do
        local t = addToggle(espRender, 'HealthBars', 'Health bars')
        addColor(t, 'barGood', 'Health bar (full)')
        addColor(t, 'barBad',  'Health bar (empty)')
    end
    addToggle(espRender, 'Outline', 'Text outline')
    addColor(addToggle(espRender, 'TextUsesCategory', 'Use type colour on text',
        'off = all text uses the Text colour picker'), 'text', 'Text colour')

    local espDetail = Tabs.ESP:AddRightGroupbox('Label details')
    addToggle(espDetail, 'Health',       'Health values')
    addToggle(espDetail, 'Distance',     'Distance')
    addToggle(espDetail, 'Tribe',        'Tribe name')
    addToggle(espDetail, 'DisplayNames', 'Use display names')
    espDetail:AddDivider()
    addToggle(espDetail, 'Ammo',         'Ammo count (turrets / ammo boxes)')
    addToggle(espDetail, 'Slots',        'Slot occupancy')
    addToggle(espDetail, 'Occupancy',    'Capacity percent')
    addToggle(espDetail, 'Owner',        'Placed by name')

    local espAppearance = Tabs.ESP:AddRightGroupbox('Appearance')
    addSlider(espAppearance, 'TextSize',        'Text size',       10,   40,    0, ' px')
    addSlider(espAppearance, 'TextOpacity',     'Text opacity',    25,   100,   0, '%')
    addSlider(espAppearance, 'BoxThickness',    'Box thickness',   1,    5,     0, ' px')
    addSlider(espAppearance, 'FillOpacity',     'Fill opacity',    0,    100,   0, '%')
    addSlider(espAppearance, 'MaxDistance',     'Render distance', 200,  50000, 0, ' studs')
    addSlider(espAppearance, 'MaxMarkers',      'Max markers',     50,   2000,  0, '')
    addSlider(espAppearance, 'ScanInterval',    'Rescan interval', 0.25, 5,     2, ' s')
    addSlider(espAppearance, 'RefreshInterval', 'Data refresh',    0.05, 2,     2, ' s')

    local espSync = Tabs.ESP:AddRightGroupbox('Container sync')
    addToggle(espSync, 'SlotPoll', 'Live slot sync (server)')
    -- Balance.Inventory.InteractReach = 10 studs (measured to the box surface) + server slack
    -- 0.5 + 16 * ping(max 0.3 s) = up to ~15.3 studs.  Requests beyond that get no reply
    -- (checked live: nothing came back from boxes 134 and 299 studs away).  The slider is
    -- measured to the box centre, so large boxes need a little extra; 24 is the useful cap.
    addSlider(espSync, 'SlotNear',  'Slot sync reach',   6, 24, 0, ' studs',
        'server limit: 10 studs to the box surface plus ping slack (up to about 15). farther boxes never answer')
    containerStatusLabel = espSync:AddLabel('ContainerStatus', {
        Text = 'slot counts: server answers within ~10 studs. contents: open a box once. both stay on the ESP with their age.',
        DoesWrap = true,
    })
end

--------------------------------------------------------------------
-- COMBAT  (aimbot)
--------------------------------------------------------------------
do
    local cbAim = Tabs.Combat:AddLeftGroupbox('Aimbot')
    addToggleKey(
        addToggle(cbAim, 'Aim', 'Enable aimbot',
            'master switch. use the key box next to it to bind a key; right-click the key box to pick Toggle / Hold / Always'),
        'AimKey', HotkeyDefaults.AimKey[1], 'Aimbot')
    addDropdown(cbAim, 'AimMode', 'Mode', AimModeNames,
        'Silent: weapon raycast is redirected to the target while you fire, camera stays put.  Lock: camera glides onto the target.  Snap: one flick toward the target when you click.')
    addDropdown(cbAim, 'AimPart', 'Target part', AimPartNames,
        'which part of the target to aim at. players use their R15 parts; creatures use their Hitbox box (head = front-top of the box, see notes)')
    addSlider(cbAim, 'AimSmooth', 'Smoothness', 0, 95, 0, '%',
        'Lock mode only. 0 = instant snap onto the target, higher = slower and more gradual')
    addDropdown(cbAim, 'AimActivation', 'Lock active when', AimActivationNames,
        'Lock mode only: when the camera is allowed to move')
    addToggle(cbAim, 'AimTurnBody', 'Turn character with camera', 'Lock mode: also yaws your character toward the target')
    cbAim:AddLabel('Cycle mode key'):AddKeyPicker('AimModeKey', {
        Default = HotkeyDefaults.AimModeKey[1], Mode = 'Press', NoUI = true, Text = 'Cycle aim mode',
        Callback = function()
            local cur = table.find(AimModeNames, Options.AimMode.Value) or 1
            Options.AimMode:SetValue(AimModeNames[cur % #AimModeNames + 1])
        end,
    })
    cbAim:AddLabel(
        canHook
            and 'silent aim uses a __namecall hook: your weapon raycast is redirected to the target within the fov; the camera stays put. fallback yaw is used if the hook is not allowed.'
            or  'executor lacks hookmetamethod: silent aim falls back to character yaw and server input only.',
        true
    )

    local cbRange = Tabs.Combat:AddLeftGroupbox('Range & FOV')
    addSlider(cbRange, 'AimFov', 'FOV', 5, 90, 0, ' deg', 'angle from the crosshair a target must be inside')
    addSlider(cbRange, 'AimMaxDistance', 'Max distance', 20, 1200, 0, ' studs')
    addColor(addToggle(cbRange, 'ShowFov', 'Show FOV ring'), 'fov', 'FOV ring / status colour')

    local cbStatus = Tabs.Combat:AddLeftGroupbox('Status')
    aimStatusLabel = cbStatus:AddLabel('AimStatus', { Text = 'aimbot off', DoesWrap = true })

    local cbTargets = Tabs.Combat:AddRightGroupbox('Targets')
    addToggle(cbTargets, 'AimPlayers',      'Aim at players / NPCs')
    addToggle(cbTargets, 'AimCreatures',    'Aim at creatures')
    addToggle(cbTargets, 'AimWild',         'Include wild')
    addToggle(cbTargets, 'AimTamed',        'Include tamed')
    addToggle(cbTargets, 'AimSleepersOnly', 'Sleepers only (creatures)')
    addSlider(cbTargets, 'AimMinLevel', 'Min creature level', 0, 300, 0, '')
    addToggle(cbTargets, 'AimSkipOwnTribe', 'Skip own tribe / allies', 'never target your own tribe or its tames')
    addToggle(cbTargets, 'AimVisibleOnly',  'Visible targets only', 'raycast check; skips targets behind walls')

    local cbPick = Tabs.Combat:AddRightGroupbox('Target selection')
    addDropdown(cbPick, 'AimPriority', 'Priority', AimPriorityNames,
        'Balanced = crosshair angle weighted with distance (the old behaviour)')
    addSlider(cbPick, 'AimStickiness', 'Stickiness', 0, 2, 1, ' s', 'keeps the previous target for this long before switching')

    local cbPredict = Tabs.Combat:AddRightGroupbox('Prediction')
    addToggle(cbPredict, 'AimPrediction', 'Lead moving targets')
    addSlider(cbPredict, 'AimLeadMs', 'Lead time', 0, 200, 0, ' ms', 'uncalibrated: tune against your weapon projectile speed')

    local cbTrig = Tabs.Combat:AddRightGroupbox('Triggerbot')
    addToggleKey(addToggle(cbTrig, 'TriggerBot', 'Triggerbot',
        'clicks for you while a valid target is inside the small cone below. uses the aimbot target filters, target part and visible-only. idle while typing, in menus or in freecam'),
        'TriggerKey', HotkeyDefaults.TriggerKey[1], 'Triggerbot')
    addSlider(cbTrig, 'TriggerFov', 'Trigger FOV', 0.5, 15, 1, ' deg', 'its own cone around the crosshair, separate from the aimbot FOV')
    addSlider(cbTrig, 'TriggerRange', 'Max range', 20, 600, 0, ' studs')
    addSlider(cbTrig, 'TriggerDelay', 'Reaction delay', 0, 400, 0, ' ms', 'how long a target has to stay in the cone before it fires')
    addSlider(cbTrig, 'TriggerInterval', 'Click interval', 60, 500, 0, ' ms', 'time between clicks while the target stays in the cone (semi-auto weapons need a fresh click)')
    addColor(addToggle(cbTrig, 'ShowTriggerFov', 'Show trigger ring'), 'trig', 'Trigger ring colour')
end

--------------------------------------------------------------------
-- MOVEMENT
--------------------------------------------------------------------
do
    local mvFly = Tabs.Movement:AddLeftGroupbox('Fly')
    addToggleKey(addToggle(mvFly, 'Fly', 'Fly'), 'FlyKey', HotkeyDefaults.FlyKey[1], 'Fly')
    addSlider(mvFly, 'FlySpeed', 'Fly speed', 4, MOVE_SPEED_CAP, 0, ' studs/s',
        'capped at the fastest speed the server accepts without pulling you back (about 24 studs/s)')
    mvFly:AddLabel('wasd relative to camera · space up · left ctrl down. speed is capped at the highest value the server does not rubber-band', true)

    local mvNoclip = Tabs.Movement:AddLeftGroupbox('Noclip')
    addToggleKey(addToggle(mvNoclip, 'Noclip', 'Noclip'), 'NoclipKey', HotkeyDefaults.NoclipKey[1], 'Noclip')
    addSlider(mvNoclip, 'NoclipSpeed', 'Walk speed while noclipping', 8, MOVE_SPEED_CAP, 0, ' studs/s',
        'capped at the fastest speed the server accepts without pulling you back')
    mvNoclip:AddLabel('turns off your character collision. speed is capped so the server does not rubber-band you. walk speed is restored when noclip is turned off', true)

    local mvPhase = Tabs.Movement:AddRightGroupbox('Phase')
    addToggleKey(addToggle(mvPhase, 'Phase', 'Phase through structures'), 'PhaseKey', HotkeyDefaults.PhaseKey[1], 'Phase')
    addSlider(mvPhase, 'PhaseRadius', 'Phase radius', 4, 30, 0, ' studs')
    mvPhase:AddLabel('drops collision on walls, meshes and props around your body (not the floor under your feet, not terrain) and restores it once you leave', true)

    local mvFreecam = Tabs.Movement:AddRightGroupbox('Freecam')
    addToggleKey(addToggle(mvFreecam, 'Freecam', 'Freecam',
        'detaches the camera from your character. your character stays where it is'), 'FreecamKey', HotkeyDefaults.FreecamKey[1], 'Freecam')
    addSlider(mvFreecam, 'FreecamSpeed', 'Freecam speed', 5, 500, 0, ' studs/s')
    addSlider(mvFreecam, 'FreecamBoost', 'Shift boost', 1, 10, 1, 'x', 'speed multiplier while holding shift')
    mvFreecam:AddLabel('wasd move · space / e up · ctrl / q down · shift boost · hold right mouse to look. movement keys do not move your character while it is on. aimbot is paused.', true)
    mvFreecam:AddButton({
        Text = 'Teleport to freecam, then exit',
        Func = function() F.freecamTp() end,
        Tooltip = 'moves your character to where the freecam is (in guard-safe steps of about 22 studs/s, collision off on the way) and leaves freecam',
    })
    mvFreecam:AddLabel('Freecam teleport key'):AddKeyPicker('FreecamTpKey', {
        Default = HotkeyDefaults.FreecamTpKey[1], Mode = 'Press', NoUI = true, Text = 'Freecam teleport',
        Callback = function() F.freecamTp() end,
    })

    -- extras
    local mvExtra = Tabs.Movement:AddLeftGroupbox('Extras')
    addToggle(mvExtra, 'WalkOnWater', 'Walk on water',
        'keeps an invisible client-side platform on the water surface under your feet. start from land or jump onto the water')
    addToggleKey(addToggle(mvExtra, 'AutoWalk', 'Auto walk', 'holds forward (camera direction) until switched off'),
        'AutoWalkKey', HotkeyDefaults.AutoWalkKey[1], 'Auto walk')
    addToggleKey(addToggle(mvExtra, 'HighJump', 'High jump', 'adds upward speed when you jump, to the height below'),
        'HighJumpKey', HotkeyDefaults.HighJumpKey[1], 'High jump')
    addSlider(mvExtra, 'HighJumpHeight', 'Jump height', 8, 40, 0, ' studs')
    addToggle(mvExtra, 'Dash', 'Dash', 'short burst forward. bind a key below (a burst this short stays under the speed guard)')
    mvExtra:AddLabel('Dash key'):AddKeyPicker('DashKey', {
        Default = HotkeyDefaults.DashKey[1], Mode = 'Press', NoUI = true, Text = 'Dash',
        Callback = function() F.dash() end,
    })
    addSlider(mvExtra, 'DashSpeed', 'Dash speed', 25, 70, 0, ' studs/s')
    addSlider(mvExtra, 'DashTime', 'Dash time', 0.1, 0.4, 2, ' s')
    addToggleKey(addToggle(mvExtra, 'InstantTurn', 'Instant turn', 'your character always faces where the camera looks'),
        'InstantTurnKey', HotkeyDefaults.InstantTurnKey[1], 'Instant turn')
    mvExtra:AddButton({ Text = 'Copy position', Func = function() F.copyPosition() end,
        Tooltip = 'copies your x, y, z to the clipboard' })
    mvExtra:AddLabel('Copy position key'):AddKeyPicker('CopyPosKey', {
        Default = HotkeyDefaults.CopyPosKey[1], Mode = 'Press', NoUI = true, Text = 'Copy position',
        Callback = function() F.copyPosition() end,
    })

    local mvStatus = Tabs.Movement:AddRightGroupbox('Status')
    moveStatusLabel = mvStatus:AddLabel('MoveStatus', { Text = 'all movement off', DoesWrap = true })
    mvStatus:AddButton({
        Text = 'Turn all movement off',
        Func = function()
            Toggles.Fly:SetValue(false)
            Toggles.Noclip:SetValue(false)
            Toggles.Phase:SetValue(false)
            Toggles.Freecam:SetValue(false)
        end,
        Tooltip = 'switches fly, noclip and phase off and restores collision',
    })
end

--------------------------------------------------------------------
-- GRAPHICS (ARK-ini style toggles)
--------------------------------------------------------------------
local gxPvp = Tabs.Graphics:AddLeftGroupbox('PvP visibility')
local gxFps = Tabs.Graphics:AddRightGroupbox('FPS boost')
local GfxKeys = {
    'GfxHideGrass', 'GfxHideLeaves', 'GfxHideTrees', 'GfxHideRocks', 'GfxHideWater',
    'GfxNoFog', 'GfxNoShadows', 'GfxFullBright', 'GfxClearWater',
}
addToggle(gxPvp, 'GfxHideGrass',  'Hide grass / foliage',  nil, queueGfx)
addToggle(gxPvp, 'GfxHideLeaves', 'Hide leaves / canopy',  nil, queueGfx)
addToggle(gxPvp, 'GfxHideTrees',  'Hide trees / trunks',   nil, queueGfx)
addToggle(gxPvp, 'GfxHideRocks',  'Hide rocks / boulders', nil, queueGfx)
addToggle(gxPvp, 'GfxHideWater',  'Hide water',            nil, queueGfx)
addToggle(gxPvp, 'GfxClearWater', 'Clear water (see in and through)', 'terrain water becomes fully transparent with no reflections, so you can see into it from above and out of it from below, and the underwater fog and tint go away. enforced every frame', queueGfx)
addToggle(gxFps, 'GfxNoFog',      'No fog',        nil, queueGfx)
addToggle(gxFps, 'GfxNoShadows',  'No shadows',    nil, queueGfx)
addToggle(gxFps, 'GfxFullBright', 'Full bright',   nil, queueGfx)
gxFps:AddDivider()
gxFps:AddButton({
    Text = 'Restore everything (pve mode)',
    Func = function()
        for _, key in ipairs(GfxKeys) do Toggles[key]:SetValue(false) end
        protect('gfx-restore', function() gfxRestoreAll() end)
    end,
    Tooltip = 'flips every graphics toggle off and re-applies',
})
gxFps:AddLabel(
    'first toggle runs a one-time workspace sweep to classify parts; new parts spawned afterwards obey the toggles via DescendantAdded. toggles persist in your saved config.',
    true
)

--------------------------------------------------------------------
-- MISC  (client helpers)
--------------------------------------------------------------------
do
    local ArmorSlotNames = { 'Head', 'Chest', 'Gloves', 'Legs', 'Feet', 'Shield' }
    local mc = Tabs.Misc:AddLeftGroupbox('Client')
    addToggle(mc, 'AutoSprint', 'Auto sprint', 'sends the game\'s own sprint signal while you move (stops when you stand still, crouch or ride)')
    addToggle(mc, 'NoFall', 'No fall damage',
        'limits your fall speed to just under the safe-impact speed. unverified: the server computes fall damage, check it on a short drop first')
    addToggle(mc, 'AntiKnockback', 'Anti knockback',
        'removes velocity / force pushes the game puts on your root (spike walls etc). unverified against every source; may block parachute-style forces')
    addToggle(mc, 'NoSandBlind', 'No sand blind', 'keeps the sand worm blinding screen (BW_SandBlind) switched off')
    addToggle(mc, 'AntiAfk', 'Anti AFK', 'stops the idle kick by answering Roblox\'s idle signal')

    local ma = Tabs.Misc:AddRightGroupbox('Auto armor')
    addToggle(ma, 'AutoArmor', 'Auto armor',
        'swaps a worn piece for one from your inventory when it gets low, and fills an empty slot when a piece breaks. needs spare armor in your inventory')
    ma:AddDropdown('ArmorSlots', { Values = ArmorSlotNames, Default = 1, Multi = true, Text = 'Armor slots',
        Tooltip = 'which equipment slots auto armor looks after' })
    Options.ArmorSlots:SetValue({ Head = true, Chest = true, Gloves = true, Legs = true, Feet = true })
    addSlider(ma, 'ArmorReplaceAt', 'Replace at durability', 0, 90, 0, '%', 'a worn piece at or below this is swapped for the healthiest spare; if every spare is low too, the least-damaged one is still used until it breaks. 0 = only when broken')
    addToggle(ma, 'ArmorSameOnly', 'Same piece only', 'only swap in the same armor item, never a different one')
    addToggle(ma, 'ArmorSpare', 'Swap in a spare when a piece breaks')

    local mdp = Tabs.Misc:AddRightGroupbox('Desync and pickup')
    addToggleKey(addToggle(mdp, 'Desync', 'Desync (fake lag)',
        'throttles how often your position is sent to the server (S2PhysicsSenderRate), so other players aim at a stale spot and rewound hit checks miss. unverified against real players. pauses while you shoot'),
        'DesyncKey', HotkeyDefaults.DesyncKey[1], 'Desync')
    addSlider(mdp, 'DesyncRate', 'Position sends per second', 1, 8, 0, ' /s', 'lower = more lag (the game default is 15). 3 is about a third of a second')
    addToggle(mdp, 'DesyncPauseShooting', 'Pause while shooting', 'restores normal sending while the fire button is held, so your own shots keep a valid origin')
    addToggleKey(addToggle(mdp, 'AutoPickup', 'Auto pickup',
        'picks up dropped items and loot bags within range using the game\'s PickUpItem / PickUpAllNearby (rate limited to 3 per second). unverified: needs a world check of the drop attributes'),
        'PickupKey', HotkeyDefaults.PickupKey[1], 'Auto pickup')
    addSlider(mdp, 'PickupRange', 'Pickup range', 2, 10, 0, ' studs', 'the game only accepts pickups within its interact reach (about 10 studs)')

    local ms = Tabs.Misc:AddLeftGroupbox('Session')
    addToggle(ms, 'FpsCapOn', 'FPS cap', 'applies the limit below through the executor (setfpscap). off restores the original limit',
        function() F.applyFpsCap() end)
    addSlider(ms, 'FpsCap', 'FPS limit', 20, 360, 0, ' fps')
    Options.FpsCap:OnChanged(function() if C.FpsCapOn then F.applyFpsCap() end end)
    ms:AddButton({ Text = 'Rejoin', Func = function() F.rejoin() end, Tooltip = 'reconnects to this server' })
    ms:AddLabel('Rejoin key'):AddKeyPicker('RejoinKey', {
        Default = HotkeyDefaults.RejoinKey[1], Mode = 'Press', NoUI = true, Text = 'Rejoin',
        Callback = function() F.rejoin() end,
    })
    ms:AddButton({ Text = 'Server hop', Func = function() F.serverHop() end,
        Tooltip = 'joins a different public server of this place. unverified for this game\'s teleport setup' })
    ms:AddLabel('Server hop key'):AddKeyPicker('HopKey', {
        Default = HotkeyDefaults.HopKey[1], Mode = 'Press', NoUI = true, Text = 'Server hop',
        Callback = function() F.serverHop() end,
    })
end

--------------------------------------------------------------------
-- RIDDEN DINOS (Movement tab)
--------------------------------------------------------------------
do
    local mb = Tabs.Movement:AddRightGroupbox('Ridden dinos')
    mb:AddLabel('applies while you ride. a watchdog backs the boost off by itself if the server starts correcting your ride', true)
    addToggleKey(addToggle(mb, 'MountInstantTurn', 'Instant turn', 'the mount turns to where you steer immediately instead of at its slow turn rate'),
        'MountTurnKey', HotkeyDefaults.MountTurnKey[1], 'Mount instant turn')
    addToggleKey(addToggle(mb, 'MountSpeed', 'Mount speed', 'multiplies the walking and sprinting speed of the creature you ride'),
        'MountSpeedKey', HotkeyDefaults.MountSpeedKey[1], 'Mount speed')
    addSlider(mb, 'MountSpeedMult', 'Speed multiplier', 1, 1.5, 2, 'x', 'unmeasured: the safe maximum for mounts has to be found by riding; the watchdog lowers it when the server pushes back')
end

--------------------------------------------------------------------
-- RESOURCES (ESP tab) and AUTO FARM (Automation tab)
--------------------------------------------------------------------
do
    local rb = Tabs.ESP:AddRightGroupbox('Resources')
    rb:AddLabel('ore, stone, plants and other harvestable nodes the game has loaded around you (the server only streams nodes that are fairly close)', true)
    addToggleKey(addToggle(rb, 'ResourceEsp', 'Resource ESP', 'labels every enabled resource type with its distance'),
        'ResourceKey', HotkeyDefaults.ResourceKey[1], 'Resource ESP')
    addSlider(rb, 'ResourceMax', 'Max distance', 50, 1500, 0, ' studs')
    addSlider(rb, 'ResourceMarkers', 'Max markers', 10, 150, 0, '', 'nearest first, keeps the cost per frame low')
    for _, g in ipairs(F.resGroups) do
        local k = 'ResOn_' .. g.key
        Defaults[k] = true; C[k] = true
        local t = addToggle(rb, k, g.label, 'show ' .. g.label:lower())
        t:AddColorPicker('ResCol_' .. g.key, { Default = g.color, Title = g.label })
    end

    local fb = Tabs.Automation:AddLeftGroupbox('Auto farm')
    fb:AddLabel('walks to the nearest node of the types you tick and harvests it with the game\'s own Harvest request. it pauses for enemy players like the crafting route and stops when your pack is heavy', true)
    F.farmStatusLabel = fb:AddLabel('status: idle', true)
    addToggleKey(addToggle(fb, 'AutoFarm', 'Auto farm', 'needs the right tool in your hands for rocks and trees; plants and berries are picked by hand',
        function() F.farmSet(C.AutoFarm) end), 'FarmKey', HotkeyDefaults.FarmKey[1], 'Auto farm')
    local labels = {}
    for _, g in ipairs(F.resGroups) do labels[#labels + 1] = g.label end
    fb:AddDropdown('FarmTypes', { Values = labels, Default = 1, Multi = true, Text = 'Farm these', Tooltip = 'tick one or more' })
    Options.FarmTypes:SetValue({})
    addSlider(fb, 'FarmRange', 'Search range', 30, 800, 0, ' studs', 'only nodes inside this distance are used')
    addToggle(fb, 'FarmUnload', 'Unload when heavy', 'walks to your recorded Output box spot and stores the resources, then carries on; without one it stops')

    -- items an Output box can be limited to / that farming keeps in your pack: every resource that appears in a recipe
    F.acceptIds = {}
    local acceptLabels = {}
    do
        local seenId = {}
        local function add(id)
            if type(id) ~= 'string' or id:sub(1, 4) ~= 'res.' or seenId[id] then return end
            seenId[id] = true
            local d = ItemDefs and ItemDefs.get and ItemDefs.get(id)
            local label = (d and d.name) or id
            if F.acceptIds[label] then label = label .. ' (' .. id .. ')' end
            F.acceptIds[label] = id
            acceptLabels[#acceptLabels + 1] = label
        end
        for _, r in pairs(F.recipeByLabel or {}) do
            for _, ing in ipairs(r.ingredients or {}) do
                add(ing.id)
                for _, id in ipairs(ing.ids or {}) do add(id) end
            end
            add(r.id)
        end
        table.sort(acceptLabels)
    end
    function F.farmKeepSet()
        local set = {}
        for label, on in pairs(Options.FarmKeep and Options.FarmKeep.Value or {}) do
            if on and F.acceptIds[label] then set[F.acceptIds[label]] = true end
        end
        return set
    end
    -- unverified: riding needs the ride controller's own input, which cannot be driven from outside the focus-free remotes
    function F.farmTameSpot(tag, spot)
        return false, 'tame farming is not built yet (see the report)'
    end

    local fs = Tabs.Automation:AddLeftGroupbox('Farm spots and put-away')
    fs:AddLabel('1) tick what to farm under "Farm these"  2) stand where the resources are, set Spot type to Farm spot in "Route spots", press Record  3) switch on "Farm at recorded farm spots" and Auto farm. it walks to each spot, farms everything in range, puts the haul away, then moves on', true)
    addToggle(fs, 'FarmUseSpots', 'Farm at recorded farm spots', 'off = the old behaviour, farm whatever is near you')
    addDropdown(fs, 'FarmMode', 'Farm mode for new spots', { 'Player', 'Tame' }, 'Player: you harvest with your tool or hands. Tame: unverified and not built yet, such spots are skipped with a message')
    addSlider(fs, 'FarmSpotRadius', 'Radius for new spots', 20, 200, 0, ' studs', 'nodes this far from the spot count as part of it')
    addSlider(fs, 'FarmRestWait', 'Rest before revisiting a spot', 5, 300, 0, ' s', 'rocks and plants need time to come back')
    addToggle(fs, 'FarmPutAway', 'Put the haul away after each spot', 'walks to your Output boxes and stores every resource except the ones in "Keep in pack"')
    fs:AddDropdown('FarmKeep', { Values = acceptLabels, Default = 1, Multi = true, Text = 'Keep in pack (never put away)', Tooltip = 'wood you need for crafting, for instance' })
    Options.FarmKeep:SetValue({})
    fs:AddDropdown('OutputAccepts', { Values = acceptLabels, Default = 1, Multi = true, Text = 'New Output box takes only', Tooltip = 'tick items to limit the next Output box you record (a forge that takes ore and wood). nothing ticked = takes everything not claimed by a limited box' })
    Options.OutputAccepts:SetValue({})
end

--------------------------------------------------------------------
-- AUTOMATION
--------------------------------------------------------------------
do
    local ab = Tabs.Automation:AddLeftGroupbox('Breeding farm')
    ab:AddLabel('turn it on in your base. it works on every tame of your tribe within range of the spot where you switched it on', true)
    addToggle(ab, 'BreedFarm', 'Breeding farm',
        'feeds hungry tames, claims new babies and does the imprint care they ask for. unverified: baby care actions (needs the care item for food care)')
    addSlider(ab, 'BreedRange', 'Range', 10, 120, 0, ' studs')
    addSlider(ab, 'BreedFeedBelow', 'Feed below', 5, 95, 0, '%', 'feeds with the game\'s "any food" option from your inventory')
    addToggle(ab, 'BreedWalk', 'Walk to targets', 'walks (about 18 studs/s) to a tame that needs something, then stops next to it')
    addToggle(ab, 'BreedAlerts', 'Imprint alerts', 'notification when a baby asks for care')
    addToggle(ab, 'BreedWarn', 'Warnings', 'notification for starving or low-food tames')

    local sv = Tabs.Automation:AddRightGroupbox('Auto eat and drink')
    sv:AddLabel('eats the first food item in your pack when food drops below the slider, and fires the game\'s Drink request when water is low. it does not search for food or water for you', true)
    addToggle(sv, 'AutoEat', 'Auto eat', 'unverified: uses any item the game marks as food, raw meat included')
    addSlider(sv, 'EatBelow', 'Eat below', 5, 90, 0, '%')
    addToggle(sv, 'AutoDrink', 'Auto drink', 'unverified: whether Drink() needs you to stand at water')
    addSlider(sv, 'DrinkBelow', 'Drink below', 5, 90, 0, '%')

    -- [SortContainer(container, 'type'|'name'|'weight'), MergeStacks(container), TransferAll(from, to) | read from the game's own
    --  InventoryUI/MobileInventory calls, checked live 2026-12-17: sort by type and merge worked on the pack]
    local it = Tabs.Automation:AddRightGroupbox('Inventory tools')
    it:AddLabel('the same requests the game\'s own inventory buttons send. "Take all" and "Put all" work on the box that is open', true)
    addDropdown(it, 'InvSort', 'Sort pack by', { 'type', 'name', 'weight' })
    it:AddButton({ Text = 'Sort pack', Func = function() F.fire('SortContainer', 'inv', C.InvSort or 'type') end })
    it:AddButton({ Text = 'Merge stacks in pack', Func = function() F.fire('MergeStacks', 'inv') end })
    it:AddButton({ Text = 'Take all from open box', Func = function()
        local ok, sn = pcall(InventoryUI.snapshot)
        if ok and sn and sn.ext then F.fire('TransferAll', 'ext', 'inv') else F.notify('open a box first', 3) end
    end })
    it:AddButton({ Text = 'Put all into open box', Func = function()
        local ok, sn = pcall(InventoryUI.snapshot)
        if ok and sn and sn.ext then F.fire('TransferAll', 'inv', 'ext') else F.notify('open a box first', 3) end
    end })

    local ac = Tabs.Automation:AddRightGroupbox('Auto craft')
    ac:AddLabel('pick a recipe, switch it on, and the script spams the craft request for it like an auto clicker. it stops by itself when the ingredients run out. station recipes need that station open', true)
    addToggle(ac, 'AutoCraft', 'Auto craft', 'spams the craft request for the selected recipe until you turn it off or the ingredients run out')
    ac:AddDropdown('CraftRecipe', { Values = F.recipeLabels, Default = nil, Multi = false, Searchable = true,
        Text = ('Recipe to craft (%d)'):format(#F.recipeLabels), Tooltip = 'type to search' })
    addSlider(ac, 'CraftBatch', 'Amount per click', 1, 100, 0, '', 'how many to queue with each request')
    addSlider(ac, 'CraftDelay', 'Delay between clicks', 300, 3000, 0, ' ms', 'lower is faster; kept at 300 ms or more to stay under the server rate limit')
end

do
    local rt = Tabs.Automation:AddLeftGroupbox('Crafting route')
    rt:AddLabel('records spots where you stand, then crafts in every crafter you switched on, restocks from a supply box and stores the result in an output box. it only ever uses the spots you recorded', true)
    F.routeStatusLabel = rt:AddLabel('status: idle', true)
    addToggleKey(addToggle(rt, 'RouteOn', 'Run crafting route',
        'visits your recorded crafters in order, queues the recipe in each, moves on while one is busy, collects the output and stores it',
        function() F.routeSet(C.RouteOn) end),
        'RouteKey', HotkeyDefaults.RouteKey[1], 'Crafting route')
    addSlider(rt, 'RouteDepositAt', 'Store output when carrying over', 30, 100, 0, '%', 'also the weight limit when taking ingredients out of the supply box')
    addSlider(rt, 'RoutePauseRadius', 'Pause when an enemy is within', 0, 500, 0, ' studs', 'only enemy players count, never your tribe or allies. farther away than this the route keeps going. 0 = never pause')
    addToggle(rt, 'RoutePauseLos', 'Only pause if they can see me', 'inside the radius, pause only while the enemy has a clear line of sight to you')
    addSlider(rt, 'RouteResume', 'Resume after clear for', 2, 30, 0, ' s')
    addDropdown(rt, 'RouteTravel', 'Travel mode', { 'Walk', 'Fast' },
        'Walk: path-finding at 18 studs/s, the way the speed guard was measured safe. Fast: straight line at 22 studs/s through walls with collisions off, no path-finding. a real teleport is reverted by the server, so Fast is stepped. Fast is unverified against the pull-back guard')
    addToggle(rt, 'RouteCraftMax', 'Craft max', 'queues the most the station allows (100) instead of the per-spot amount; it only crafts what the supply box and your pack can cover')
    addSlider(rt, 'RouteFleeHp', 'Retreat to safe spot below', 0, 90, 0, '% HP', '0 = off. needs a recorded Safe spot; the route waits there until you have healed, then carries on')
    rt:AddButton({ Text = 'Reset crafted counters', Func = function() F.routeResetStats() end })
    rt:AddButton({ Text = 'Go to safe spot', Func = function() F.routeGoSafe() end, Tooltip = 'travels to your first recorded Safe spot using the travel mode above' })

    local sp = Tabs.Automation:AddRightGroupbox('Route spots')
    sp:AddLabel('stand next to a crafting station or box, pick its type, press Record. spots are saved to a file and survive rejoining, so any base works', true)
    sp:AddInput('SpotName', { Default = '', Text = 'Spot name', Placeholder = 'Fabricator 1', Finished = false })
    sp:AddDropdown('SpotKind', { Values = { 'Crafter', 'Supply box', 'Output box', 'Safe spot', 'Farm spot' }, Default = 1, Multi = false, Text = 'Spot type' })
    sp:AddButton({ Text = 'Record spot here', Func = function() F.routeRecord() end,
        Tooltip = 'saves your position and the station or box next to you (within 12 studs)' })
    sp:AddLabel('Record spot key'):AddKeyPicker('SpotKey', {
        Default = HotkeyDefaults.SpotKey[1], Mode = 'Press', NoUI = true, Text = 'Record spot',
        Callback = function() F.routeRecord() end,
    })
    sp:AddDropdown('SpotSelect', { Values = {}, Default = nil, Multi = false, Text = 'Spots', Tooltip = 'pick one to edit it' })
    addSlider(sp, 'RouteAmount', 'Crafts per visit', 1, 100, 0, '', 'used when you assign a recipe to a crafter')
    sp:AddButton({ Text = 'Assign recipe (from Auto craft box) to selected crafter', Func = function() F.routeAssign() end })
    sp:AddButton({ Text = 'Switch selected on / off', Func = function() F.routeToggle() end })
    sp:AddButton({ Text = 'Rename selected (uses the name box)', Func = function() F.routeRename() end })
    sp:AddButton({ Text = 'Move selected up', Func = function() F.routeMove(-1) end })
    sp:AddButton({ Text = 'Move selected down', Func = function() F.routeMove(1) end })
    sp:AddButton({ Text = 'Show recipe plan for selected', Func = function() F.routePlan() end,
        Tooltip = 'lists what the crafter needs and which parts the route would craft first' })
    sp:AddButton({ Text = 'Walk to selected', Func = function() F.routeWalkToSelected() end })
    sp:AddButton({ Text = 'Delete selected', Func = function() F.routeDelete() end })
    Options.SpotSelect:OnChanged(function()
        local l = Options.SpotSelect.Value
        local s = nil
        for _, sp2 in ipairs(F.routeSpots or {}) do
            if l and l:sub(1, #('#' .. sp2.id .. ' ')) == '#' .. sp2.id .. ' ' then s = sp2 end
        end
        if s then F.routeSelect(s.id) end
    end)
end

--------------------------------------------------------------------
-- CONFIG
--------------------------------------------------------------------
local cfDiag = Tabs.Config:AddLeftGroupbox('Diagnostics')
diagLabel = cfDiag:AddLabel('DiagText', { Text = 'collecting data…', DoesWrap = true })

local cfKeys = Tabs.Config:AddRightGroupbox('Hotkeys')
cfKeys:AddLabel('Unload'):AddKeyPicker('UnloadKey', {
    Default = HotkeyDefaults.UnloadKey[1], Mode = 'Press', NoUI = true, Text = 'Unload',
    Callback = function() Library:Unload() end,
})
cfKeys:AddLabel(
    'aimbot / fly / noclip / phase keys sit next to their toggles. the cycle-aim-mode key is in Combat. the menu key is in UI Settings. click a key box, press a key or mouse button.',
    true
)

local function resetHotkeys()
    for idx, v in pairs(HotkeyDefaults) do
        if Options[idx] then Options[idx]:SetValue({ v[1], v[2] }) end
    end
end

local function resetAll()
    for key, def in pairs(Defaults) do
        local t = Toggles[key]
        if t then t:SetValue(def) end
        local o = Options[key]
        if o and (typeof(def) == 'number' or typeof(def) == 'string') then o:SetValue(def) end
    end
    for key, col in pairs(DefaultColors) do
        local o = Options['Col_' .. key]
        if o then o:SetValueRGB(col) end
    end
    protect('gfx-reset', function() gfxRestoreAll() end)
end

local cfReset = Tabs.Config:AddRightGroupbox('Reset')
cfReset:AddButton({
    Text = 'Reset hotkeys to defaults',
    Func = resetHotkeys,
})
cfReset:AddButton({
    Text = 'Reset all settings to defaults',
    Func = resetAll,
    DoubleClick = true,
    Tooltip = 'double click. resets toggles, sliders, dropdowns, colours; hotkeys are separate. does not touch saved config files.',
})

--------------------------------------------------------------------
-- UI SETTINGS (menu, themes, config files)
--------------------------------------------------------------------
local MenuGroup = Tabs['UI Settings']:AddLeftGroupbox('Menu')

MenuGroup:AddToggle('KeybindMenuOpen', {
    Default = Library.KeybindFrame.Visible,
    Text = 'Open Keybind Menu',
    Callback = function(value)
        Library.KeybindFrame.Visible = value
    end,
})
MenuGroup:AddToggle('ShowCustomCursor', {
    Text = 'Custom Cursor',
    Default = true,
    Callback = function(Value)
        Library.ShowCustomCursor = Value
    end,
})
MenuGroup:AddDropdown('NotificationSide', {
    Values = { 'Left', 'Right' },
    Default = 'Right',

    Text = 'Notification Side',

    Callback = function(Value)
        Library:SetNotifySide(Value)
    end,
})
MenuGroup:AddDropdown('DPIDropdown', {
    Values = { '50%', '75%', '100%', '125%', '150%', '175%', '200%' },
    Default = '100%',

    Text = 'DPI Scale',

    Callback = function(Value)
        Value = Value:gsub('%%', '')
        local DPI = tonumber(Value)

        Library:SetDPIScale(DPI)
    end,
})
MenuGroup:AddDivider()
MenuGroup:AddLabel('Menu bind')
    :AddKeyPicker('MenuKeybind', { Default = 'RightShift', NoUI = true, Text = 'Menu keybind' })

MenuGroup:AddButton('Unload', function()
    Library:Unload()
end)

Library.ToggleKeybind = Options.MenuKeybind

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)

-- configs hold MNGO settings only: no theme keys, and the menu key stays global
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ 'MenuKeybind', 'SpotName', 'SpotSelect' })

ThemeManager:SetFolder('MNGO')
SaveManager:SetFolder('MNGO/PRIMAL-Evolved')

SaveManager:BuildConfigSection(Tabs['UI Settings'])
ThemeManager:ApplyToTab(Tabs['UI Settings'])

--==================================================================
--  TRACKING, SCANNING, REGISTRATION
--==================================================================
local function register(o, kind, name, category)
    if not running or tracked[o] or not o:IsDescendantOf(workspace) or o == player.Character then return end
    local color = colorFor(kind, category)

    local label = text(overlay, {
        Size = UDim2.fromOffset(260, 60),
        AnchorPoint = Vector2.new(0.5, 1),
        TextColor3 = color,
        TextYAlignment = Enum.TextYAlignment.Bottom,
        TextWrapped = true,
        Visible = false,
        TextStrokeColor3 = Color3.new(0, 0, 0),
        ZIndex = 4, Font = Font, TextSize = C.TextSize,
    })

    local box = frame(overlay, { BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
    local fillBox = frame(box, {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = color,
        BackgroundTransparency = 0.88,
        ZIndex = 1,
    })
    local corners = {}
    for x = 0, 1 do for y = 0, 1 do for axis = 1, 2 do
        local line = frame(box, {
            AnchorPoint = Vector2.new(x, y),
            Position = UDim2.fromScale(x, y),
            BackgroundColor3 = color, ZIndex = 2,
        })
        table.insert(corners, { line = line, horizontal = axis == 1 })
    end end end

    local bar = frame(overlay, {
        BackgroundColor3 = Color3.fromRGB(30, 30, 30),
        Visible = false, ZIndex = 3,
    })
    local fill = frame(bar, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Colors.barGood,
    })

    tracked[o] = {
        kind=kind, name=name, label=label, box=box, corners=corners,
        fillBox=fillBox, bar=bar, fill=fill, last=0, color=color, category=category,
        frame=-1, sl=false, sb=false, sbar=false,
    }
    read(o, tracked[o])
end

local function remove(o)
    local d = tracked[o]; if not d then return end
    d.label:Destroy(); d.box:Destroy(); d.bar:Destroy()
    if typeof(d.containerId) == 'number' and idIndex[d.containerId] == o then idIndex[d.containerId] = nil end
    tracked[o] = nil
end

local KindMap = {
    storage='Storage', trough='Troughs', forge='Forges', smithy='Smithies',
    mortar='Mortars', vault='Vaults', station='Stations', ammo='AmmoBoxes',
    fuel='Fuel', turret='AutoTurrets', autoturret='AutoTurrets',
    heavyautoturret='HeavyTurrets', ballista='Ballistas',
}

local ContainerFragments = {
    { 'storagebox','Storage' }, { 'feedingtrough','Troughs' }, { 'ammobox','AmmoBoxes' },
    { 'craftingstation','Stations' }, { 'craftingbench','Stations' }, { 'workbench','Stations' },
    { 'mortarandpestle','Mortars' }, { 'refiningforge','Forges' }, { 'smithy','Smithies' },
    { 'standingtorch','Fuel' }, { 'campfire','Fuel' }, { 'cookingpot','Fuel' },
    { 'preservingbin','Storage' }, { 'vault','Vaults' }, { 'kiln','Forges' },
    { 'furnace','Forges' }, { 'anvil','Smithies' },
}

local TurretFragments = {
    { 'heavyautoturret','HeavyTurrets' }, { 'autoturret','AutoTurrets' },
    { 'ballista','Ballistas' }, { 'minigun','Other' }, { 'rocketturret','Other' },
    { 'cannonturret','Other' }, { 'plantspeciesx','Other' },
}

local function classifyContainer(o)
    local kind   = o:GetAttribute('ContainerKind')
    local struct = o:GetAttribute('StructId')
    if typeof(kind) == 'string' then
        local k = KindMap[string.lower(kind)]
        if k then return k end
    end
    if typeof(struct) == 'string' then
        local s = string.lower(struct)
        if string.find(s, 'turret', 1, true) then
            if string.find(s, 'heavy',    1, true) then return 'HeavyTurrets' end
            if string.find(s, 'ballista', 1, true) then return 'Ballistas' end
            return 'AutoTurrets'
        end
    end
    local name = string.lower(o.Name)
    for _, f in ipairs(TurretFragments) do
        if string.find(name, f[1], 1, true) then return f[2] end
    end
    for _, f in ipairs(ContainerFragments) do
        if string.find(name, f[1], 1, true) then return f[2] end
    end
end

local function inspect(o)
    if not running or tracked[o] or o == player.Character then return end
    if not o:IsDescendantOf(workspace) then return end
    local species = o:GetAttribute('Species')
    if typeof(species) == 'string' then
        -- the creature's Rig child model carries Species too; it is not a second creature
        local anc = o.Parent
        while anc and anc ~= workspace do
            if typeof(anc:GetAttribute('Species')) == 'string' then return end
            anc = anc.Parent
        end
        -- a Rig registered before its parent (live insert order): drop it
        for t in pairs(tracked) do
            if t ~= o and t:IsDescendantOf(o) then remove(t) end
        end
        local reg = regFor(species)
        local lvl = o:GetAttribute('Level')
        local nm = (reg and reg.name or species)..(typeof(lvl) == 'number' and (' Lv'..lvl) or '')
        register(o, 'creature', nm, 'Creatures'); return
    end
    if o:IsA('Model') and o:FindFirstChildOfClass('Humanoid') then
        local p = Players:GetPlayerFromCharacter(o)
        register(o, p and 'player' or 'npc', p and p.Name or o.Name, p and 'Players' or 'NPCs'); return
    end
    if o:IsA('Humanoid') and o.Parent and o.Parent:IsA('Model') then
        local p = Players:GetPlayerFromCharacter(o.Parent)
        register(o.Parent, p and 'player' or 'npc',
            p and p.Name or o.Parent.Name, p and 'Players' or 'NPCs'); return
    end
    if not (o:IsA('BasePart') or o:IsA('Model')) then return end
    if isContainer(o) then
        local category = classifyContainer(o)
        local title    = o:GetAttribute('Title')
        local isTurret = category == 'HeavyTurrets' or category == 'Ballistas' or category == 'AutoTurrets'
        register(o, isTurret and 'turret' or 'container',
            (typeof(title) == 'string' and title ~= '') and title or o.Name,
            category or 'Other'); return
    end
    local name = string.lower(o.Name)
    for _, f in ipairs(TurretFragments) do
        if string.find(name, f[1], 1, true) then register(o, 'turret', o.Name, f[2]); return end
    end
    for _, f in ipairs(ContainerFragments) do
        if string.find(name, f[1], 1, true) then register(o, 'container', o.Name, f[2]); return end
    end
end

--==================================================================
--  MOVEMENT
--==================================================================
local keys = {}
local flyConn, noclipConn, phaseConn
local noclipSaved, phased = {}, {}
local savedWalk = nil

local function isTyping()
    return UIS:GetFocusedTextBox() ~= nil
end

local function setFly(on)
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass('Humanoid')
    local root = char and char:FindFirstChild('HumanoidRootPart')
    if flyConn then flyConn:Disconnect(); flyConn = nil end
    if not on then
        if hum  then hum.PlatformStand = false end
        if root then root.AssemblyLinearVelocity = Vector3.zero end
        return
    end
    if not hum or not root then return end
    hum.PlatformStand = true
    flyConn = RunService.RenderStepped:Connect(function(dt)
        if isTyping() then return end
        local c = player.Character
        local r = c and c:FindFirstChild('HumanoidRootPart')
        local camera = workspace.CurrentCamera
        if not r or not camera then return end
        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W)          then dir += camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S)          then dir -= camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.D)          then dir += camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.A)          then dir -= camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space)      then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl)then dir -= Vector3.yAxis end
        if dir.Magnitude > 0 then dir = dir.Unit end
        -- one movement source only (position steps; velocity stays zero) so the real speed
        -- equals the slider value and never exceeds what the server's speed guard accepts
        local speed = math.min(C.FlySpeed, MOVE_SPEED_CAP)
        r.AssemblyLinearVelocity = Vector3.zero
        r.CFrame = r.CFrame + dir * speed * math.min(dt, 0.1)
    end)
end

local function setNoclip(on)
    if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass('Humanoid')
    if not on then
        for p in pairs(noclipSaved) do
            if p.Parent then pcall(function() p.CanCollide = true end) end
        end
        table.clear(noclipSaved)
        if hum and savedWalk then pcall(function() hum.WalkSpeed = savedWalk end) end
        savedWalk = nil
        return
    end
    if hum then savedWalk = hum.WalkSpeed end
    noclipConn = RunService.Stepped:Connect(function()
        local c = player.Character
        if not c then return end
        for _, d in ipairs(c:GetDescendants()) do
            if d:IsA('BasePart') and d.CanCollide then
                noclipSaved[d] = true
                d.CanCollide = false
            end
        end
        local h = c:FindFirstChildOfClass('Humanoid')
        local want = math.min(C.NoclipSpeed, MOVE_SPEED_CAP)
        if h and math.abs(h.WalkSpeed - want) > 0.5 then
            h.WalkSpeed = want
        end
    end)
end

-- vertical extent of a part's bounding box (handles rotated parts and meshes)
local function partTopBottom(p)
    local cf, sz = p.CFrame, p.Size
    local half = (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y
        + math.abs(cf.LookVector.Y) * sz.Z) * 0.5
    return cf.Position.Y + half, cf.Position.Y - half
end

local PHASE_MAX_PARTS = 160
local function setPhase(on)
    if phaseConn then phaseConn:Disconnect(); phaseConn = nil end
    if not on then
        for p in pairs(phased) do
            if p.Parent then pcall(function() p.CanCollide = true end) end
        end
        table.clear(phased); D.phased = 0; return
    end
    phaseConn = RunService.Stepped:Connect(function()
        local char = player.Character
        local root = char and char:FindFirstChild('HumanoidRootPart')
        if not root then return end
        local radius = C.PhaseRadius
        local rp = root.Position
        local feetY = rp.Y - 3                      -- floor you stand on ends here
        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { char }
        params.MaxParts = PHASE_MAX_PARTS
        -- column around the body: from just under the knees to above the head
        local okq, parts = pcall(function()
            return workspace:GetPartBoundsInBox(
                CFrame.new(rp.X, rp.Y + 1, rp.Z), Vector3.new(radius * 2, 9, radius * 2), params)
        end)
        local now = os.clock()
        if okq and parts then
            for _, p in ipairs(parts) do
                if p.CanCollide and p.ClassName ~= 'Terrain' and not p:IsDescendantOf(char) then
                    local okp, top = pcall(partTopBottom, p)
                    -- keep anything whose top is at foot level: that is the ground / floor slab
                    if okp and top > feetY + 0.7 then
                        if pcall(function() p.CanCollide = false end) then phased[p] = now end
                    end
                end
            end
        end
        for p, t in pairs(phased) do
            if not p.Parent then
                phased[p] = nil
            else
                if p.CanCollide then phased[p] = now end   -- game re-enabled it, keep tracking
                if now - t > 1.2 then
                    local okd, d = pcall(function() return (p.Position - rp).Magnitude end)
                    if not okd or d > radius * 1.6 + p.Size.Magnitude * 0.5 then
                        pcall(function() p.CanCollide = true end); phased[p] = nil
                    end
                end
            end
        end
        local n = 0
        for _ in pairs(phased) do n += 1 end
        D.phased = n
    end)
end

--------------------------------------------------------------------
-- FREECAM
-- Scriptable camera driven from a render-step bind (Camera + 3: after the game's
-- BW_Camera at Camera + 1, before the ESP bind at Camera + 4).  The movement keys are sunk
-- through ContextActionService so the character does not walk while flying the
-- camera.  Right mouse held = look.  Everything is restored on disable / unload.
--------------------------------------------------------------------
local CAS = game:GetService('ContextActionService')
local FC_BIND, FC_SINK = 'MNGOFreecam', 'MNGOFreecamSink'
local fcSaved
local fcYaw, fcPitch, fcPos = 0, 0, Vector3.zero

local function setFreecam(on)
    pcall(function() RunService:UnbindFromRenderStep(FC_BIND) end)
    pcall(function() CAS:UnbindAction(FC_SINK) end)
    if not on then
        local sv = fcSaved
        fcSaved = nil
        if sv then
            pcall(function()
                UIS.MouseBehavior = sv.mouse
                local cam = workspace.CurrentCamera
                if cam then
                    cam.CameraType = sv.type
                    if sv.subject and sv.subject.Parent then cam.CameraSubject = sv.subject end
                    cam.CFrame = sv.cf
                    cam.FieldOfView = sv.fov
                end
            end)
        end
        return
    end
    local cam = workspace.CurrentCamera
    if not cam then return end
    fcSaved = { type = cam.CameraType, subject = cam.CameraSubject, cf = cam.CFrame, fov = cam.FieldOfView, mouse = UIS.MouseBehavior }
    local look = cam.CFrame.LookVector
    fcYaw   = math.atan2(-look.X, -look.Z)
    fcPitch = math.asin(math.clamp(look.Y, -1, 1))
    fcPos   = cam.CFrame.Position
    cam.CameraType = Enum.CameraType.Scriptable
    CAS:BindActionAtPriority(FC_SINK, function() return Enum.ContextActionResult.Sink end, false, 3000,
        Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space,
        Enum.KeyCode.LeftControl, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.LeftShift)
    RunService:BindToRenderStep(FC_BIND, Enum.RenderPriority.Camera.Value + 3, function(dt)
        if not running then return end
        local c = workspace.CurrentCamera
        if not c then return end
        if c.CameraType ~= Enum.CameraType.Scriptable then c.CameraType = Enum.CameraType.Scriptable end
        local typing = isTyping()
        local looking = not typing and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        if fcSaved and fcSaved.mouse == Enum.MouseBehavior.Default then
            UIS.MouseBehavior = looking and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
        end
        if looking then
            local delta = UIS:GetMouseDelta()
            fcYaw   = fcYaw - delta.X * 0.0035
            fcPitch = math.clamp(fcPitch - delta.Y * 0.0035, -1.5, 1.5)
        end
        local rot = CFrame.fromEulerAnglesYXZ(fcPitch, fcYaw, 0)
        local dir = Vector3.zero
        if not typing then
            if UIS:IsKeyDown(Enum.KeyCode.W) then dir += rot.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= rot.LookVector end
            if UIS:IsKeyDown(Enum.KeyCode.D) then dir += rot.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= rot.RightVector end
            if UIS:IsKeyDown(Enum.KeyCode.Space) or UIS:IsKeyDown(Enum.KeyCode.E) then dir += Vector3.yAxis end
            if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.Q) then dir -= Vector3.yAxis end
        end
        if dir.Magnitude > 0 then dir = dir.Unit end
        local boost = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and C.FreecamBoost or 1
        fcPos += dir * C.FreecamSpeed * boost * math.min(dt, 0.1)
        c.CFrame = CFrame.new(fcPos) * rot
    end)
end

connect(player.CharacterAdded, function()
    task.wait(1)
    if not running then return end
    -- force re-apply on respawn
    if C.Noclip then noclipActive = false end
    if C.Fly    then flyActive    = false end
    if C.Phase  then phaseActive  = false end
end)

do -- V52 feature block (locals kept out of the main chunk: Luau allows 200)
--==================================================================
--  V52 FEATURES: client helpers, movement extras, automation
--  Every remote used here comes from Shared.Net's schema (checked in the scan notes):
--    SetSprint(bool)  MoveItem(from,slot,to,toSlot,count)  TameAction(id,action,arg)
--    Craft('inv'|'ext', recipeId, count)
--  Anything that depends on server behaviour that could not be observed is labelled
--  "unverified" in its tooltip.
--==================================================================
local TeleportService = game:GetService('TeleportService')
local HttpService     = game:GetService('HttpService')
local VirtualUser
pcall(function() VirtualUser = game:GetService('VirtualUser') end)

local Balance, TameStore
pcall(function() Balance     = require(RS.BadWave.Shared.Config.Balance) end)
pcall(function() TameStore   = require(RS.BadWave.Client.TameStore) end)

local function notify(msg, secs)
    pcall(function() Library:Notify(tostring(msg), secs or 4) end)
end
F.notify = notify

local function me()
    local char = player.Character
    local hum  = char and char:FindFirstChildOfClass('Humanoid')
    local root = char and char:FindFirstChild('HumanoidRootPart')
    return char, hum, root
end

local function netFire(name, ...)
    if not Net then return false end
    local ok, err = pcall(Net.fire, name, ...)
    if not ok then log('ERROR', 'net ' .. name .. ': ' .. tostring(err)) end
    return ok
end
F.fire = netFire

local feat = {
    sprintSent = false, sprintAt = 0,
    armorAt = 0, armorMoved = {}, armorLast = {},
    waterPlatform = nil,
    jumpHum = nil, jumpConn = nil,
    dashUntil = 0, dashDir = nil, dashReadyAt = 0,
    turnSaved = nil,
    kbConn = nil, kbChar = nil,
    walk = nil,                      -- { target = Vector3, stop = studs, giveUp = clock }
    breedAnchor = nil, breedAt = 0, breedAlert = {}, breedSkip = {}, breedFed = {},
    craftAt = 0, craftLast = 0,
    fcTp = nil,                      -- stepped teleport state
    fpsOriginal = nil,
}

--------------------------------------------------------------------
-- shared walker: moves the character toward a point at a speed the movement guard accepts
local WALK_SPEED = 18
function F.walkTo(pos, stopDist, timeout)
    feat.walk = { target = pos, stop = stopDist or 5, giveUp = os.clock() + (timeout or 25) }
end
function F.cancelWalk() feat.walk = nil end

local function stepWalk(dt, char, hum, root)
    local w = feat.walk
    if not w then return end
    if not root or not hum or hum.Health <= 0 or os.clock() > w.giveUp or C.Freecam
       or UIS:GetFocusedTextBox() ~= nil then
        feat.walk = nil
        return
    end
    -- any manual movement key cancels it
    for _, k in ipairs({ Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D }) do
        if UIS:IsKeyDown(k) then feat.walk = nil return end
    end
    -- never drive a character that is sitting, in a bed, riding or knocked out
    local stance = tostring(char:GetAttribute('Stance') or ''):lower()
    if hum.Sit or hum.SeatPart ~= nil or char:GetAttribute('RidingId') ~= nil or stance == 'sleep' or stance == 'sleeping' or stance == 'bed'
       or hum:GetState() == Enum.HumanoidStateType.Seated or hum:GetState() == Enum.HumanoidStateType.Dead then
        feat.walk = nil
        D.walkBlocked = (D.walkBlocked or 0) + 1
        return
    end
    local d = Vector3.new(w.target.X - root.Position.X, 0, w.target.Z - root.Position.Z)
    if d.Magnitude <= w.stop then feat.walk = nil return end
    -- stuck against a wall or a structure: hop twice, then give the walk up so the caller can move on
    local now = os.clock()
    w.lastPos = w.lastPos or root.Position
    w.lastAt = w.lastAt or now
    if now - w.lastAt >= 0.6 then
        local a, b = root.Position, w.lastPos
        local moved = Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
        if moved < 0.8 then
            w.stuck = (w.stuck or 0) + 1
            if w.stuck <= 2 then hum.Jump = true
            elseif w.stuck >= 4 then
                feat.walk = nil
                feat.walkStuck = now
                D.walkStuck = (D.walkStuck or 0) + 1
                return
            end
        else
            w.stuck = 0
        end
        w.lastPos, w.lastAt = root.Position, now
    end
    local u = d.Unit * WALK_SPEED
    pcall(hum.Move, hum, d.Unit, false)          -- keeps the walk animation and facing natural
    local v = root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity = Vector3.new(u.X, v.Y, u.Z)
end

--------------------------------------------------------------------
-- CLIENT
local function stepAutoSprint(now, char, hum)
    local moving = hum.MoveDirection.Magnitude > 0.1
    local blocked = char:GetAttribute('RidingId') ~= nil or hum.Sit or UIS:GetFocusedTextBox() ~= nil
    local stance = char:GetAttribute('Stance')
    if stance == 'crouch' or stance == 'prone' then blocked = true end
    local want = C.AutoSprint and moving and not blocked
    if want then
        if not feat.sprintSent or now - feat.sprintAt >= 1.0 then
            if netFire('SetSprint', true) then feat.sprintSent, feat.sprintAt = true, now end
        end
    elseif feat.sprintSent then
        netFire('SetSprint', false)
        feat.sprintSent = false
    end
end

local fallCap
local function stepNoFall(hum, root)
    local st = hum:GetState()
    if st ~= Enum.HumanoidStateType.Freefall and st ~= Enum.HumanoidStateType.Jumping then return end
    if not fallCap then
        local fb = Balance and Balance.Fall
        local safe = fb and tonumber(fb.SafeHeight)
        fallCap = safe and math.sqrt(2 * workspace.Gravity * safe) * 0.9 or 40
    end
    local v = root.AssemblyLinearVelocity
    if v.Y < -fallCap then root.AssemblyLinearVelocity = Vector3.new(v.X, -fallCap, v.Z) end
end

-- anti knockback: pushes from the game arrive as velocity / force instances on the root
-- (SpikeWallClient holds a constraint for 0.25 s), so those are removed as they appear
local KNOCK_CLASSES = { LinearVelocity = true, BodyVelocity = true, VectorForce = true, BodyForce = true,
    BodyThrust = true, BodyPosition = true, AlignPosition = true, BodyGyro = false }
local KNOCK_KEEP = { 'swim', 'float', 'buoy', 'chute', 'grapple', 'raft', 'mnc', 'mngo' }
local function knockbackCandidate(d, hum)
    if not KNOCK_CLASSES[d.ClassName] then return false end
    if hum and hum:GetState() == Enum.HumanoidStateType.Swimming then return false end
    local n = string.lower(d.Name)
    for _, k in ipairs(KNOCK_KEEP) do if n:find(k, 1, true) then return false end end
    return true
end
local function hookKnockback(char)
    if feat.kbConn then feat.kbConn:Disconnect(); feat.kbConn = nil end
    feat.kbChar = char
    if not char then return end
    feat.kbConn = char.DescendantAdded:Connect(function(d)
        if not (running and C.AntiKnockback) then return end
        local hum = char:FindFirstChildOfClass('Humanoid')
        if knockbackCandidate(d, hum) then
            D.knockRemoved = (D.knockRemoved or 0) + 1
            task.defer(function() pcall(function() d:Destroy() end) end)
        end
    end)
end

local function stepSandBlind()
    local g = playerGui:FindFirstChild('BW_SandBlind')
    if g and g:IsA('ScreenGui') and g.Enabled then
        g.Enabled = false
        D.sandBlocked = (D.sandBlocked or 0) + 1
    end
end

-- auto armor -------------------------------------------------------
local function armorSlotNames() return (ItemDefs and ItemDefs.EQUIP_SLOTS) or { 'Head', 'Chest', 'Gloves', 'Legs', 'Feet', 'Shield' } end

local function stepAutoArmor(now)
    if not (InventoryUI and ItemDefs and Net) then return end
    if now - feat.armorAt < 1.0 then return end
    feat.armorAt = now
    local snap = InventoryUI.snapshot and InventoryUI.snapshot()
    if not snap or type(snap.c) ~= 'table' then return end
    local equip, inv = snap.c.equip or {}, snap.c.inv or {}
    local names = armorSlotNames()
    local picked = Options.ArmorSlots and Options.ArmorSlots.Value or {}
    local pct = C.ArmorReplaceAt
    for idx, slotName in ipairs(names) do
        if picked[slotName] then
            local eq = equip[idx]
            if eq and eq.i then feat.armorLast[idx] = eq.i end
            local need, wantId, wornD = false, nil, 0
            if eq and eq.i then
                local def = ItemDefs.get(eq.i)
                if pct > 0 and def and (def.maxDurability or 0) > 0 and (eq.d or 1) * 100 <= pct then
                    need, wantId, wornD = true, eq.i, (eq.d or 1)
                end
            elseif C.ArmorSpare and feat.armorLast[idx] then
                need, wantId = true, feat.armorLast[idx]    -- the piece broke: slot is empty
            end
            if need and (feat.armorMoved[idx] or 0) + 3 < now then
                local bestSlot, bestD
                for s, it in pairs(inv) do
                    if type(it) == 'table' and it.i then
                        local def = ItemDefs.get(it.i)
                        if def and def.equipSlot == slotName and (not C.ArmorSameOnly or it.i == wantId) then
                            local d = it.d or 1
                            -- freshest first; when everything is low, still use the healthiest damaged piece,
                            -- but only if it beats what is worn by a margin (no ping-pong)
                            if d > 0 and d > wornD + 0.02 and (not bestD or d > bestD) then bestSlot, bestD = s, d end
                        end
                    end
                end
                if bestSlot then
                    feat.armorMoved[idx] = now
                    netFire('MoveItem', 'inv', bestSlot, 'equip', idx, 1)
                    D.armorSwaps = (D.armorSwaps or 0) + 1
                    notify(('auto armor: %s swapped'):format(slotName), 3)
                    return    -- one move per cycle
                end
            end
        end
    end
end

-- anti afk ---------------------------------------------------------
if VirtualUser then
    connect(player.Idled, function()
        if not (C.AntiAfk or C.RouteOn or C.AutoFarm) then return end
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
        D.afkKicksBlocked = (D.afkKicksBlocked or 0) + 1
    end)
    -- belt and braces: Roblox's 20 minute idle timer is reset by this in-game virtual click, no real mouse or key is touched,
    -- so it keeps working while the window is in the background
    task.spawn(function()
        while running do
            task.wait(240)
            if running and (C.AntiAfk or C.RouteOn or C.AutoFarm) then
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new())
                end)
                D.afkKeepalives = (D.afkKeepalives or 0) + 1
            end
        end
    end)
end

-- fps cap ----------------------------------------------------------
local function applyFpsCap()
    local set = rawget(genv, 'setfpscap') or (function() local ok, f = pcall(function() return setfpscap end) return ok and f or nil end)()
    if type(set) ~= 'function' then return false end
    if feat.fpsOriginal == nil then
        local get = (function() local ok, f = pcall(function() return getfpscap end) return ok and f or nil end)()
        local ok, v = false, nil
        if get then ok, v = pcall(get) end
        feat.fpsOriginal = (ok and tonumber(v)) or 60
    end
    pcall(set, C.FpsCapOn and C.FpsCap or feat.fpsOriginal)
    return true
end
F.applyFpsCap = applyFpsCap

-- rejoin / server hop ----------------------------------------------
function F.rejoin()
    notify('rejoining this server…')
    local ok, err = pcall(function()
        if #Players:GetPlayers() <= 1 then
            TeleportService:Teleport(game.PlaceId, player)
        else
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
        end
    end)
    if not ok then notify('rejoin failed: ' .. tostring(err), 6) end
end

function F.serverHop()
    notify('looking for another server…')
    task.spawn(function()
        local ok, body = pcall(function()
            return game:HttpGet(('https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100'):format(game.PlaceId))
        end)
        if not ok then notify('server hop failed (server list): ' .. tostring(body), 6) return end
        local okj, data = pcall(HttpService.JSONDecode, HttpService, body)
        if not okj or type(data) ~= 'table' or type(data.data) ~= 'table' then
            notify('server hop failed: unexpected server list', 6) return
        end
        local pool = {}
        for _, s in ipairs(data.data) do
            if s.id ~= game.JobId and (s.playing or 0) < (s.maxPlayers or 0) then table.insert(pool, s.id) end
        end
        if #pool == 0 then notify('no other server with a free slot found', 6) return end
        local pick = pool[math.random(1, #pool)]
        local okt, err = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, player) end)
        if not okt then notify('server hop failed: ' .. tostring(err), 6) end
    end)
end

--------------------------------------------------------------------
-- MOVEMENT EXTRAS
local function stepWalkOnWater(char, hum, root)
    local plat = feat.waterPlatform
    if not C.WalkOnWater then
        if plat then plat:Destroy(); feat.waterPlatform = nil end
        return
    end
    if not plat or not plat.Parent then
        plat = Instance.new('Part')
        plat.Name = 'MNGO_WaterWalk'
        plat.Anchored = true
        plat.CanTouch = false
        plat.CanQuery = false
        plat.Transparency = 1
        plat.Size = Vector3.new(10, 1, 10)
        plat.Parent = workspace
        feat.waterPlatform = plat
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char, plat }
    params.IgnoreWater = false
    local top = root.Position + Vector3.new(0, 4, 0)
    local hit = workspace:Raycast(top, Vector3.new(0, -40, 0), params)
    if hit and hit.Material == Enum.Material.Water then
        plat.CFrame = CFrame.new(hit.Position.X, hit.Position.Y - 0.5, hit.Position.Z)
        -- only solid when your feet are at / above the surface, so swimming still works from below
        plat.CanCollide = (root.Position.Y - 3) >= (hit.Position.Y - 1.5)
        D.onWater = true
    else
        plat.CanCollide = false
        plat.CFrame = CFrame.new(0, -5000, 0)
        D.onWater = false
    end
end

local function stepHighJump(hum, root)
    if feat.jumpHum ~= hum then
        if feat.jumpConn then feat.jumpConn:Disconnect(); feat.jumpConn = nil end
        feat.jumpHum = hum
        feat.jumpConn = hum.StateChanged:Connect(function(_, new)
            if new ~= Enum.HumanoidStateType.Jumping or not (running and C.HighJump) then return end
            local r = root
            local v = r.AssemblyLinearVelocity
            local up = math.sqrt(2 * workspace.Gravity * C.HighJumpHeight)
            r.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, up), v.Z)
            D.highJumps = (D.highJumps or 0) + 1
        end)
    end
end

function F.dash()
    local now = os.clock()
    if not C.Dash or now < feat.dashReadyAt then return end
    local _, hum, root = me()
    if not root or not hum then return end
    local dir = hum.MoveDirection
    if dir.Magnitude < 0.1 then
        local cam = workspace.CurrentCamera
        local look = cam and cam.CFrame.LookVector or root.CFrame.LookVector
        dir = Vector3.new(look.X, 0, look.Z)
    end
    if dir.Magnitude < 0.01 then return end
    feat.dashDir = dir.Unit
    feat.dashUntil = now + C.DashTime
    feat.dashReadyAt = now + C.DashTime + 0.8
    D.dashes = (D.dashes or 0) + 1
end

local function stepDash(now, root)
    if feat.dashDir and now < feat.dashUntil then
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(feat.dashDir.X * C.DashSpeed, v.Y, feat.dashDir.Z * C.DashSpeed)
    elseif feat.dashDir then
        feat.dashDir = nil
    end
end

local function stepInstantTurn(hum, root)
    if C.InstantTurn and not C.Freecam and UIS:GetFocusedTextBox() == nil then
        local cam = workspace.CurrentCamera
        if not cam then return end
        local look = cam.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude < 0.01 then return end
        if feat.turnSaved == nil then feat.turnSaved = hum.AutoRotate end
        hum.AutoRotate = false
        root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
        root.AssemblyAngularVelocity = Vector3.zero
    elseif feat.turnSaved ~= nil then
        hum.AutoRotate = feat.turnSaved
        feat.turnSaved = nil
    end
end

local TURN_BIND = 'MNGOInstantTurn'
pcall(function() RunService:UnbindFromRenderStep(TURN_BIND) end)
local function snapTurn()
    if not (running and C.InstantTurn) then return end
    local _, hum, root = me()
    if hum and root and hum.Health > 0 then protect('instant-turn', stepInstantTurn, hum, root) end
end
-- the camera moves at RenderPriority.Camera (200); this runs right after it, so the body uses this frame's camera
RunService:BindToRenderStep(TURN_BIND, Enum.RenderPriority.Camera.Value + 6, snapTurn)
-- and once more just before physics so the replicated orientation is the camera's too
connect(RunService.Stepped, snapTurn)
local AUTOWALK_BIND = 'MNGOAutoWalk'
pcall(function() RunService:UnbindFromRenderStep(AUTOWALK_BIND) end)
-- the game's own movement is bound at Input + 1; this runs after it so the call is not overwritten
RunService:BindToRenderStep(AUTOWALK_BIND, Enum.RenderPriority.Input.Value + 2, function()
    if not running or not C.AutoWalk or C.Freecam or UIS:GetFocusedTextBox() ~= nil then return end
    local _, hum = me()
    if hum and hum.Health > 0 and not hum.Sit then
        hum:Move(Vector3.new(0, 0, -1), true)
        D.autoWalkFrames = (D.autoWalkFrames or 0) + 1
    end
end)

function F.copyPosition()
    local _, _, root = me()
    if not root then return end
    local p = root.Position
    local s = string.format('%.1f, %.1f, %.1f', p.X, p.Y, p.Z)
    local ok = false
    pcall(function()
        local f = setclipboard or toclipboard
        if f then f(s); ok = true end
    end)
    notify(ok and ('copied position: ' .. s) or ('position: ' .. s .. ' (no clipboard function)'), 4)
    print('[MNGO] position ' .. s)
end

-- freecam teleport: the server rubber-bands jumps, so the character is moved in guard-safe steps
local TP_SPEED = 22
function F.freecamTp()
    if not freecamActive then notify('turn freecam on first, move it, then teleport', 4) return end
    local char, hum, root = me()
    if not root or not hum or hum.Health <= 0 then return end
    if hum.Sit or hum.SeatPart ~= nil then notify('not teleporting while seated or in a bed', 4) return end
    local target = fcPos
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char }
    local hit = workspace:Raycast(target, Vector3.new(0, -10, 0), params)
    if hit then target = Vector3.new(target.X, hit.Position.Y + 3.2, target.Z) end
    local saved = {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA('BasePart') and d.CanCollide then saved[d] = true; d.CanCollide = false end
    end
    feat.fcTp = { target = target, saved = saved, deadline = os.clock() + (target - root.Position).Magnitude / TP_SPEED + 8 }
    -- leave freecam now so the camera follows the character on its way
    if Toggles.Freecam then Toggles.Freecam:SetValue(false) end
    D.freecamTps = (D.freecamTps or 0) + 1
end

local function finishFcTp()
    local s = feat.fcTp
    feat.fcTp = nil
    if not s then return end
    for p in pairs(s.saved) do
        if p.Parent then pcall(function() p.CanCollide = true end) end
    end
end

local function stepFcTp(dt, root)
    local s = feat.fcTp
    if not s then return end
    if not root or os.clock() > s.deadline then finishFcTp() return end
    local d = s.target - root.Position
    local step = TP_SPEED * math.min(dt, 0.1)
    if d.Magnitude <= step then
        root.CFrame = CFrame.new(s.target) * (root.CFrame - root.CFrame.Position)
        root.AssemblyLinearVelocity = Vector3.zero
        finishFcTp()
        return
    end
    root.CFrame = root.CFrame + d.Unit * step
    root.AssemblyLinearVelocity = Vector3.zero
end

--------------------------------------------------------------------
-- AUTOMATION: breeding farm
local function creatureModelsById()
    local map = {}
    local folder = workspace:FindFirstChild('BadWaveCreatures')
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            local id = m:GetAttribute('CreatureId')
            if id then map[id] = m end
        end
    end
    return map
end

local function alertOnce(key, text, secs)
    local now = os.clock()
    if (feat.breedAlert[key] or 0) + (secs or 30) > now then return end
    feat.breedAlert[key] = now
    notify(text, 5)
end

local REACH = 8
local function stepBreeding(now, root)
    if not C.BreedFarm then
        feat.breedAnchor = nil
        return
    end
    if not root or not TameStore then return end
    if not feat.breedAnchor then feat.breedAnchor = root.Position end
    if now - feat.breedAt < 1.5 then return end
    feat.breedAt = now
    local models = creatureModelsById()
    local list = TameStore.list()
    local walking = feat.walk ~= nil
    local count, fed, claimed, cared = 0, 0, 0, 0
    for _, e in pairs(list) do
        if type(e) == 'table' and type(e.id) == 'number' and type(e.x) == 'number' and type(e.z) == 'number' then
            local dx, dz = e.x - feat.breedAnchor.X, e.z - feat.breedAnchor.Z
            if math.sqrt(dx * dx + dz * dz) <= C.BreedRange and e.state ~= 'Dead' then
                count += 1
                local model = models[e.cid]
                local pos = model and model:GetPivot().Position or Vector3.new(e.x, root.Position.Y, e.z)
                local dist = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
                local name = (e.name and e.name ~= '' and e.name) or tostring(e.sp)
                local skipUntil = feat.breedSkip[e.id]
                if not skipUntil or skipUntil < now then
                    local acted = false
                    -- unclaimed baby
                    local isBaby = type(e.adultIn) == 'number' and e.adultIn > 0
                    if isBaby and e.claimed == false then
                        if dist <= REACH then
                            netFire('TameAction', e.id, 'claim', true); claimed += 1; acted = true
                            feat.breedSkip[e.id] = now + 5
                        elseif C.BreedWalk and not walking then
                            F.walkTo(pos, REACH - 2); walking = true; acted = true
                        end
                    end
                    -- imprint care the baby is asking for from you
                    local careKind = model and model:GetAttribute('CareKind')
                    if not acted and isBaby and type(careKind) == 'string'
                       and model:GetAttribute('Imprinter') == player.UserId then
                        if C.BreedAlerts then alertOnce('care' .. e.id, ('imprint: %s wants %s'):format(name, careKind), 60) end
                        if dist <= REACH then
                            if careKind == 'walk' then netFire('TameAction', e.id, 'follow', true)
                            else netFire('TameAction', e.id, 'care', careKind) end
                            cared += 1; acted = true
                            feat.breedSkip[e.id] = now + 8
                        elseif C.BreedWalk and not walking then
                            F.walkTo(pos, REACH - 2); walking = true; acted = true
                        end
                    end
                    -- hungry
                    local mf = tonumber(e.mfood) or 0
                    local pct = mf > 0 and (tonumber(e.food) or 0) / mf * 100 or 100
                    if not acted and pct < C.BreedFeedBelow then
                        if C.BreedWarn then alertOnce('hungry' .. e.id, ('%s is at %d%% food'):format(name, math.floor(pct)), 45) end
                        if dist <= REACH then
                            netFire('TameAction', e.id, 'feed', 'auto')
                            fed += 1; acted = true
                            feat.breedSkip[e.id] = now + 20
                        elseif C.BreedWalk and not walking then
                            F.walkTo(pos, REACH - 2); walking = true; acted = true
                        end
                    end
                    if C.BreedWarn and e.starving then alertOnce('starve' .. e.id, ('%s is starving'):format(name), 60) end
                end
            end
        end
    end
    D.breedStats = string.format('in range %d | fed %d claimed %d cared %d', count, fed, claimed, cared)
end

--------------------------------------------------------------------
-- AUTOMATION: auto craft
local function itemCount(inv, itemId)
    local n = 0
    for _, it in pairs(inv) do
        if type(it) == 'table' and it.i == itemId then n += (it.q or 1) end
    end
    return n
end

-- auto eat / drink ---------------------------------------------------
-- [player attrs Food/MaxFood/Water/MaxWater read live 2026-12-17 | remotes UseItem(container, slot), Drink() from Net schema]
-- unverified: which items are safe to eat (any ItemDefs entry with a food table is used, raw meat included) and whether Drink() needs water nearby
local function stepSurvival(now)
    if not (C.AutoEat or C.AutoDrink) or not InventoryUI or not Net then return end
    if now - (feat.eatAt or 0) < 3 then return end
    feat.eatAt = now
    local function pct(a, b)
        local v, m = player:GetAttribute(a), player:GetAttribute(b)
        if type(v) ~= 'number' or type(m) ~= 'number' or m <= 0 then return nil end
        return v / m * 100
    end
    if C.AutoEat then
        local f = pct('Food', 'MaxFood')
        if f and f < C.EatBelow then
            local ok, snapT = pcall(InventoryUI.snapshot)
            if ok and type(snapT) == 'table' and type(snapT.c) == 'table' then
                for _, cont in ipairs({ 'inv', 'hotbar' }) do
                    for slot, e in pairs(snapT.c[cont] or {}) do
                        local d = type(e) == 'table' and ItemDefs and ItemDefs.get and ItemDefs.get(e.i)
                        if d and type(d.food) == 'table' then
                            netFire('UseItem', cont, slot)
                            D.eats = (D.eats or 0) + 1
                            return
                        end
                    end
                end
                if now - (feat.eatWarn or 0) > 60 then
                    feat.eatWarn = now
                    notify('auto eat: no food in your inventory', 5)
                end
            end
        end
    end
    if C.AutoDrink then
        local w = pct('Water', 'MaxWater')
        if w and w < C.DrinkBelow then
            netFire('Drink')
            D.drinks = (D.drinks or 0) + 1
        end
    end
end

local function stepAutoCraft(now)
    if not C.AutoCraft or not InventoryUI or not Net then return end
    if now - feat.craftAt < math.max(300, C.CraftDelay) / 1000 then return end
    feat.craftAt = now
    local label = Options.CraftRecipe and Options.CraftRecipe.Value
    local r = label and F.recipeByLabel[label]
    if not r then
        if not feat.craftWarned then feat.craftWarned = true; notify('auto craft: pick a recipe first', 4) end
        return
    end
    feat.craftWarned = nil
    local snap = InventoryUI.snapshot and InventoryUI.snapshot()
    if not snap or type(snap.c) ~= 'table' then return end
    local inv = snap.c.inv or {}
    local byHand = false
    for _, st in ipairs(r.stations or {}) do
        if st == 'player_inventory' then byHand = true end
    end
    if not byHand and not (snap.ext and snap.ext ~= false) then return end   -- wait for the station to be open
    local maxN, known = C.CraftBatch, false
    local pool = inv
    if not byHand then pool = (snap.ext and snap.ext ~= false and snap.ext.entries) or {} end
    for _, ing in ipairs(r.ingredients or {}) do
        local qty = math.max(1, ing.qty or 1)
        local have = 0
        for _, id in ipairs(ing.ids or {}) do have += itemCount(pool, id) end
        if ing.ids then
            known = true
            maxN = math.min(maxN, math.floor(have / qty))
        end
    end
    if known and maxN < 1 then
        C.AutoCraft = false
        if Toggles.AutoCraft then Toggles.AutoCraft:SetValue(false) end
        notify('auto craft stopped: out of ingredients', 5)
        return
    end
    netFire('Craft', byHand and 'inv' or 'ext', r.id, math.max(1, maxN))
    D.craftsQueued = (D.craftsQueued or 0) + math.max(1, maxN)
end

--------------------------------------------------------------------
-- DESYNC (fake lag) via the physics sender rate
do
    local getff = (function() local ok, f = pcall(function() return getfflag end) return ok and f or nil end)()
    local setff = (function() local ok, f = pcall(function() return setfflag end) return ok and f or nil end)()
    local FLAG = 'S2PhysicsSenderRate'
    local original, applied, resumeAt = nil, nil, 0
    local mouseDown = UIS.IsMouseButtonPressed
    local function write(rate)
        if not setff then return false end
        if applied == rate then return true end
        local ok = pcall(setff, FLAG, tostring(rate))
        if ok then applied = rate end
        return ok
    end
    F.desyncAvailable = function() return setff ~= nil and getff ~= nil end
    F.desyncStep = function(now)
        if not (setff and getff) then
            if C.Desync then C.Desync = false; notify('desync needs setfflag / getfflag from the executor', 5) end
            return
        end
        if C.Desync then
            if original == nil then
                local ok, v = pcall(getff, FLAG)
                original = (ok and tonumber(v)) or 15
            end
            local shooting = C.DesyncPauseShooting and mouseDown(UIS, Enum.UserInputType.MouseButton1)
            if shooting then resumeAt = now + 0.4 end
            if now < resumeAt then write(original) else write(C.DesyncRate) end
            D.desyncRate = applied
        elseif original ~= nil then
            write(original)
            original, applied = nil, nil
            D.desyncRate = nil
        end
    end
    F.desyncTeardown = function()
        if original ~= nil and setff then pcall(setff, FLAG, tostring(original)) end
        original, applied = nil, nil
    end
end

--------------------------------------------------------------------
-- AUTO PICKUP: dropped items / loot bags in workspace.BadWaveContainers
do
    local lastAt, tried = 0, {}
    F.pickupStep = function(now, root)
        if not C.AutoPickup or not root or not Net then return end
        if now - lastAt < 0.34 then return end
        local folder = workspace:FindFirstChild('BadWaveContainers')
        if not folder then return end
        local best, bestD, bestKind
        for _, m in ipairs(folder:GetChildren()) do
            local id = m:GetAttribute('ContainerId')
            if type(id) == 'number' and (tried[id] or 0) < now then
                local bundle = m:GetAttribute('DropBundle')
                local single = m:GetAttribute('PickUp')
                local kind = m:GetAttribute('ContainerKind')
                if bundle ~= nil or single ~= nil or kind == 'bag' then
                    local ok, pv = pcall(function() return m:GetPivot().Position end)
                    if ok then
                        local d = (pv - root.Position).Magnitude
                        if d <= C.PickupRange and (not bestD or d < bestD) then
                            best, bestD = id, d
                            bestKind = (bundle ~= nil or kind == 'bag') and 'bundle' or 'single'
                        end
                    end
                end
            end
        end
        if best then
            lastAt = now
            tried[best] = now + 3        -- one try every 3 s per item; it vanishes once picked up
            netFire(bestKind == 'bundle' and 'PickUpAllNearby' or 'PickUpItem', best)
            D.pickups = (D.pickups or 0) + 1
        end
    end
end

--------------------------------------------------------------------
-- CRAFTING ROUTE: recorded spots, several crafters, supply box, output box
-- Facts used here were read from the live game (PRIMAL, 2026-12-17):
--   OpenContainer(id) works from roughly 14 studs; Craft("ext", recipe, n) queues in the open station;
--   CraftSync gives { station = { id, struct, jobs = { {r,n,e,t,x,b} } } };
--   InventoryUI.snapshot().ext = { id, struct, size, entries = { [slot] = {i,q,d} } };
--   MoveItem(fromC, slot, toC, toSlot, count) with fromC/toC = "inv" | "ext"; station ingredients are read
--   from the station's own slots, so they have to be moved in first.
;(function()
    local PathfindingService = game:GetService('PathfindingService')
    local Players = game:GetService('Players')
    local CraftDefs
    pcall(function() CraftDefs = require(RS.BadWave.Shared.CraftDefs) end)
    local SPOT_FILE = 'MNGO/PRIMAL-Evolved/spots.json'
    local SPOT_FILE_ALT = 'MNGO_spots.json'
    local ACT_RANGE = 11        -- studs from a container's pivot we act from (opening worked up to ~14)
    local FIND_RADIUS = 12      -- recorded spot -> nearest matching container
    local KIND_OF = { ['Crafter'] = 'crafter', ['Supply box'] = 'supply', ['Output box'] = 'output', ['Safe spot'] = 'safe', ['Farm spot'] = 'farm' }
    local KIND_NAME = { crafter = 'crafter', supply = 'supply', output = 'output', safe = 'safe spot', farm = 'farm spot' }

    local spots, nextId = {}, 1
    local stats = { total = 0, per = {} }
    local ready = {}            -- [spotId] = clock time the station is expected to be done
    local gen = 0
    local selectedId
    local labelToId = {}
    local openId, lastSync = nil, nil
    local paused, statusText = false, 'idle'
    local lastLabelAt = 0

    F.routeTrace = {}
    local function trace(msg)
        local t = F.routeTrace
        t[#t + 1] = ('%.1f %s'):format(os.clock() % 10000, msg)
        if #t > 300 then table.remove(t, 1) end
    end

    local function ex(name)
        local ok, f = pcall(function() return genv[name] end)
        if ok and type(f) == 'function' then return f end
        ok, f = pcall(function() return getfenv()[name] end)
        if ok and type(f) == 'function' then return f end
        return nil
    end

    ----------------------------------------------------------------
    -- persistence (own json file, so spots survive rejoins and configs)
    local function saveSpots()
        local wf, mf, isf = ex('writefile'), ex('makefolder'), ex('isfolder')
        if not wf then return false end
        local okj, data = pcall(HttpService.JSONEncode, HttpService, { v = 1, nextId = nextId, spots = spots })
        if not okj then return false end
        pcall(function()
            if mf and isf then
                if not isf('MNGO') then mf('MNGO') end
                if not isf('MNGO/PRIMAL-Evolved') then mf('MNGO/PRIMAL-Evolved') end
            end
        end)
        if pcall(wf, SPOT_FILE, data) then return true end
        return pcall(wf, SPOT_FILE_ALT, data)
    end

    local function loadSpots()
        local rf, isfile = ex('readfile'), ex('isfile')
        if not rf then return end
        for _, path in ipairs({ SPOT_FILE, SPOT_FILE_ALT }) do
            local present = true
            if isfile then local ok, v = pcall(isfile, path); present = ok and v end
            if present then
                local ok, raw = pcall(rf, path)
                if ok and type(raw) == 'string' and #raw > 2 then
                    local okj, t = pcall(HttpService.JSONDecode, HttpService, raw)
                    if okj and type(t) == 'table' and type(t.spots) == 'table' then
                        for _, s in ipairs(t.spots) do
                            if type(s) == 'table' and type(s.id) == 'number' and KIND_NAME[s.kind]
                               and type(s.x) == 'number' and type(s.y) == 'number' and type(s.z) == 'number' then
                                table.insert(spots, s)
                                nextId = math.max(nextId, s.id + 1)
                            end
                        end
                        return
                    end
                end
            end
        end
    end

    ----------------------------------------------------------------
    local function itemName(id)
        local d = ItemDefs and ItemDefs.get and ItemDefs.get(id)
        return (d and d.name) or tostring(id)
    end

    local function recipeName(id)
        local r = CraftDefs and CraftDefs.recipe and CraftDefs.recipe(id)
        return (r and r.name) or tostring(id)
    end

    local function spotLabel(s)
        local extra = ''
        if s.kind == 'crafter' then
            extra = s.recipeId and (' | ' .. recipeName(s.recipeId) .. ' x' .. tostring(s.amount or 1)) or ' | no recipe'
        end
        if s.kind == 'farm' then
            extra = (' | %s, %d studs, %d type(s)'):format(tostring(s.mode or 'Player'), tonumber(s.radius) or 60, type(s.types) == 'table' and #s.types or 0)
        elseif s.kind == 'output' and type(s.accepts) == 'table' and #s.accepts > 0 then
            extra = (' | takes %d item type(s)'):format(#s.accepts)
        end
        return ('#%d %s | %s | %s%s'):format(s.id, s.name, KIND_NAME[s.kind], s.on and 'on' or 'off', extra)
    end

    local function spotById(id)
        for i, s in ipairs(spots) do if s.id == id then return s, i end end
    end

    local function selectedSpot()
        local label = Options.SpotSelect and Options.SpotSelect.Value
        local id = label and labelToId[label]
        if not id then return nil end
        return spotById(id)
    end

    function F.routeSelect(id) selectedId = id end

    function F.routeRefresh()
        local labels = {}
        labelToId = {}
        for _, s in ipairs(spots) do
            local l = spotLabel(s)
            labels[#labels + 1] = l
            labelToId[l] = s.id
        end
        if Options.SpotSelect then
            Options.SpotSelect:SetValues(labels)
            local keep
            for l, id in pairs(labelToId) do if id == selectedId then keep = l end end
            if keep then Options.SpotSelect:SetValue(keep) end
        end
    end

    local function statsLine()
        local parts = {}
        for id, n in pairs(stats.per) do parts[#parts + 1] = ('%s %d'):format(itemName(id), n) end
        table.sort(parts)
        return ('crafted %d%s'):format(stats.total, #parts > 0 and (' (' .. table.concat(parts, ', ') .. ')') or '')
    end

    local function setStatus(text, force)
        statusText = text
        F.routeStatus = text
        local now = os.clock()
        if force or now - lastLabelAt > 0.4 then
            lastLabelAt = now
            pcall(function()
                if F.routeStatusLabel then F.routeStatusLabel:SetText('status: ' .. text .. '\n' .. statsLine()) end
            end)
        end
    end

    local farmTag
    local function alive(myGen)
        if myGen == 'free' then return running end
        if myGen ~= nil and myGen == farmTag then return running and C.AutoFarm end
        return running and C.RouteOn and myGen == gen
    end

    local function waitFor(myGen, pred, timeout)
        local t0 = os.clock()
        while alive(myGen) do
            local ok, v = pcall(pred)
            if ok and v then return true end
            if os.clock() - t0 >= timeout then return false end
            task.wait(0.15)
        end
        return false
    end

    ----------------------------------------------------------------
    -- containers
    local function findContainers(pos, kind, struct, cidHint)
        local folder = workspace:FindFirstChild('BadWaveContainers')
        local list = {}
        if not folder then return list end
        for _, m in ipairs(folder:GetChildren()) do
            local id = m:GetAttribute('ContainerId')
            if type(id) == 'number' then
                local isStation = m:GetAttribute('StationKind') ~= nil
                local match
                if kind == 'crafter' then
                    match = isStation and (not struct or m:GetAttribute('StructId') == struct)
                else
                    match = (not isStation) and m:GetAttribute('ContainerKind') == 'storage'
                end
                if match then
                    local ok, p = pcall(function() return m:GetPivot().Position end)
                    if ok then
                        local d = (p - pos).Magnitude
                        if cidHint == id then d -= 3 end
                        if d <= FIND_RADIUS then list[#list + 1] = { m = m, d = d } end
                    end
                end
            end
        end
        table.sort(list, function(x, y) return x.d < y.d end)
        return list
    end

    local function findContainer(pos, kind, struct, cidHint)
        local l = findContainers(pos, kind, struct, cidHint)
        return l[1] and l[1].m or nil
    end

    local function snap()
        local ok, s = pcall(function() return InventoryUI.snapshot() end)
        return ok and type(s) == 'table' and s or nil
    end

    local function closeBox()
        local s = snap()
        if openId or (s and s.ext) then
            netFire('CloseContainer')
            openId = nil
            task.wait(0.3)
        end
    end

    local function distTo(m)
        local _, _, root = me()
        if not root then return math.huge end
        local ok, p = pcall(function() return m:GetPivot().Position end)
        if not ok then return math.huge end
        return (p - root.Position).Magnitude
    end

    -- the container id shows up before its contents do: wait until the snapshot stops changing
    local function settle(myGen)
        local lastRev, since, t0 = nil, os.clock(), os.clock()
        while alive(myGen) and os.clock() - t0 < 2.5 do
            local s = snap()
            local rev = s and s.rev
            if rev ~= lastRev then lastRev, since = rev, os.clock()
            elseif os.clock() - since >= 0.5 then break end
            task.wait(0.1)
        end
    end

    local function ensureOpen(myGen, m)
        local id = m:GetAttribute('ContainerId')
        local s = snap()
        if s and s.ext and s.ext.id == id then openId = id return s end
        if s and s.ext then closeBox() end
        if distTo(m) > ACT_RANGE + 2 then return nil, 'too far' end
        for _ = 1, 2 do
            lastSync = nil
            netFire('OpenContainer', id)
            if waitFor(myGen, function() local s2 = snap() return s2 and s2.ext and s2.ext.id == id end, 3) then
                openId = id
                settle(myGen)
                return snap()
            end
        end
        return nil, 'did not open'
    end

    local function sumEntries(t, id)
        local n = 0
        for _, it in pairs(t or {}) do
            if type(it) == 'table' and it.i == id then n += (it.q or 1) end
        end
        return n
    end

    local function sumGroup(t, ids)
        local n = 0
        for _, id in ipairs(ids) do n += sumEntries(t, id) end
        return n
    end

    -- moves up to `amount` of the item ids (in order) between "inv" and "ext"; returns moved, reason.
    -- tops up partly filled stacks of the same item first, then uses empty slots
    local function transfer(myGen, fromC, toC, wantIds, amount)
        local s = snap()
        if not s or not s.c or not s.ext then return 0, 'no snapshot' end
        local src = fromC == 'inv' and s.c.inv or s.ext.entries
        local dst = toC == 'inv' and s.c.inv or s.ext.entries
        local dstSize = toC == 'inv' and ((s.sizes and s.sizes.inv) or 300) or (s.ext.size or 100)
        local occ, room = {}, {}
        for k, it in pairs(dst or {}) do
            occ[k] = true
            if type(it) == 'table' and it.i then
                local d = ItemDefs.get(it.i)
                local cap = d and d.stackSize or 1
                if (it.q or 1) < cap then
                    room[it.i] = room[it.i] or {}
                    room[it.i][#room[it.i] + 1] = { slot = k, free = cap - (it.q or 1) }
                end
            end
        end
        local moved = 0
        for _, id in ipairs(wantIds) do
            if moved >= amount then break end
            local slots = {}
            for k, it in pairs(src or {}) do
                if type(it) == 'table' and it.i == id then slots[#slots + 1] = k end
            end
            table.sort(slots)
            local stack = (ItemDefs.get(id) or {}).stackSize or 1
            for _, k in ipairs(slots) do
                if not alive(myGen) or moved >= amount then break end
                local left = math.min(src[k].q or 1, amount - moved)
                while left > 0 and alive(myGen) do
                    local target, take
                    for _, r in ipairs(room[id] or {}) do
                        if r.free > 0 then target, take = r.slot, math.min(left, r.free) r.free -= take break end
                    end
                    if not target then
                        for i = 1, dstSize do if not occ[i] then target = i break end end
                        if not target then return moved, 'full' end
                        occ[target] = true
                        take = math.min(left, stack)
                        if stack - take > 0 then
                            room[id] = room[id] or {}
                            room[id][#room[id] + 1] = { slot = target, free = stack - take }
                        end
                    end
                    netFire('MoveItem', fromC, k, toC, target, take)
                    trace(('move %s[%s] -> %s[%s] x%d %s'):format(fromC, tostring(k), toC, tostring(target), take, tostring(id)))
                    moved += take
                    left -= take
                    task.wait(0.1)          -- MoveItem allows 15 per second
                end
            end
        end
        return moved
    end

    ----------------------------------------------------------------
    -- other players: pause rule. Only enemy players count (own tribe and allies never pause the route).
    local function friendlyPlayer(pl)
        local o = pl:GetAttribute('BW_Owner')
        if typeof(o) == 'string' and o ~= '' then
            if ownerKeyIsMine(o) then return true end
            local tid = tonumber(o:match('^t:(%d+)$'))
            if tid and TribeStore then
                local ok, st = pcall(TribeStore.state)
                if ok and type(st) == 'table' and st.tribe and type(st.tribe.alliances) == 'table' then
                    for _, a in ipairs(st.tribe.alliances) do
                        if a.id == tid then return true end
                    end
                end
            end
        end
        local tid2 = pl:GetAttribute('BW_TribeId')
        if tid2 ~= nil and localIdentity.tribeId ~= nil and tid2 == localIdentity.tribeId then return true end
        return false
    end

    local function pauseReason()
        local rad = C.RoutePauseRadius or 0
        if rad <= 0 then return nil end
        local char, _, root = me()
        if not root then return nil end
        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= player and pl.Character and not friendlyPlayer(pl) then
                local oh = pl.Character:FindFirstChild('HumanoidRootPart')
                if oh then
                    local d = (oh.Position - root.Position).Magnitude
                    if d <= rad then
                        if not C.RoutePauseLos then
                            return ('enemy %s is %d studs away'):format(pl.Name, d)
                        end
                        local rp = RaycastParams.new()
                        rp.FilterType = Enum.RaycastFilterType.Exclude
                        rp.FilterDescendantsInstances = { char, pl.Character }
                        local head = pl.Character:FindFirstChild('Head') or oh
                        if not workspace:Raycast(head.Position, root.Position - head.Position, rp) then
                            return ('enemy %s can see you from %d studs'):format(pl.Name, d)
                        end
                    end
                end
            end
        end
        return nil
    end

    -- blocks while a player is around; returns false if the route was switched off
    local function gate(myGen)
        local clearSince
        while alive(myGen) do
            if F.surviving and not F.routeFleeing then
                if not paused then paused = true; closeBox() end
                setStatus('paused: ' .. tostring(F.surviving))
                task.wait(0.4)
                continue
            end
            if F.routeFleeing then
                if not paused then paused = true; F.cancelWalk(); closeBox() end
                setStatus('retreating to the safe spot: ' .. tostring(F.routeFleeing))
                task.wait(0.4)
                continue
            end
            local why = pauseReason()
            if why then
                clearSince = nil
                if not paused then
                    paused = true
                    F.cancelWalk()
                    closeBox()
                end
                setStatus('paused: ' .. why)
            elseif paused then
                clearSince = clearSince or os.clock()
                setStatus('paused: waiting for ' .. C.RouteResume .. ' s of clear')
                if os.clock() - clearSince >= C.RouteResume then paused = false break end
            elseif C.Freecam then
                setStatus('paused: freecam is on')
            else
                break
            end
            task.wait(0.4)
        end
        return alive(myGen)
    end

    ----------------------------------------------------------------
    -- walking (pathfinding waypoints, 18 studs/s steps through the shared walker)
    local function flatDist(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end

    local function travel(myGen, pos, stop, ignorePause)
        local char, hum, root = me()
        if not root or not hum or hum.Health <= 0 then return false end
        if flatDist(root.Position, pos) <= stop then return true end
        local function interrupted()
            if ignorePause then return false end
            return pauseReason() or F.routeFleeing or F.surviving
        end
        if C.RouteTravel == 'Fast' then
            -- stepped straight line (22 studs/s, collisions off) through the shared freecam-teleport stepper
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = { char }
            local target = pos
            local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
            if hit then target = Vector3.new(pos.X, hit.Position.Y + 3.2, pos.Z) end
            local saved = {}
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA('BasePart') and d.CanCollide then saved[d] = true; d.CanCollide = false end
            end
            feat.fcTp = { target = target, saved = saved, deadline = os.clock() + (target - root.Position).Magnitude / TP_SPEED + 8 }
            local checkAt = 0
            while feat.fcTp and alive(myGen) do
                if os.clock() >= checkAt then
                    checkAt = os.clock() + 0.3
                    if hum.Sit or hum.SeatPart ~= nil or hum.Health <= 0 then finishFcTp() return false, 'seated' end
                    if interrupted() then finishFcTp() return false, 'paused' end
                end
                task.wait(0.08)
            end
            finishFcTp()
            local _, _, r3 = me()
            return r3 ~= nil and flatDist(r3.Position, pos) <= stop + 1.5
        end
        local radii = { 2, 1, 0.5 }          -- a dense base can have no path for a wide agent: retry narrower
        local checkAt = 0
        for attempt = 1, #radii do
            local _, hum2, root2 = me()
            if not root2 or not hum2 or hum2.Health <= 0 then return false end
            if flatDist(root2.Position, pos) <= stop then return true end
            local pts = {}
            local path = PathfindingService:CreatePath({ AgentRadius = radii[attempt], AgentHeight = 5, AgentCanJump = true })
            local okp = pcall(function() path:ComputeAsync(root2.Position, pos) end)
            if okp and path.Status == Enum.PathStatus.Success then pts = path:GetWaypoints() end
            if #pts == 0 then pts = { { Position = pos, Action = Enum.PathWaypointAction.Walk } } end
            local stuck = false
            for i, wp in ipairs(pts) do
                if not alive(myGen) then return false end
                if i > 1 or #pts == 1 then
                    if wp.Action == Enum.PathWaypointAction.Jump then hum2.Jump = true end
                    F.walkTo(wp.Position, 2.5, 10)
                    while feat.walk and alive(myGen) do
                        if os.clock() >= checkAt then
                            checkAt = os.clock() + 0.3
                            if interrupted() then F.cancelWalk() return false, 'paused' end
                        end
                        task.wait(0.08)
                    end
                    if feat.walkStuck and os.clock() - feat.walkStuck < 1.5 then
                        feat.walkStuck = nil
                        trace(('walk stuck on the way to %d, %d (attempt %d)'):format(pos.X, pos.Z, attempt))
                        stuck = true
                        break
                    end
                end
            end
            if not stuck then break end
        end
        local _, _, r2 = me()
        return r2 ~= nil and flatDist(r2.Position, pos) <= stop + 1.5
    end

    ----------------------------------------------------------------
    -- recipe helpers
    local function groupsFor(r, struct)
        local rr = r
        if CraftDefs.atStation and struct then
            local ok, v = pcall(CraftDefs.atStation, r, struct)
            if ok and type(v) == 'table' then rr = v end
        end
        return rr.ingredients or {}
    end

    local function enabledSpots(kind)
        local out = {}
        for _, s in ipairs(spots) do if s.on and s.kind == kind then out[#out + 1] = s end end
        return out
    end

    local function outputIdSet()
        local set = {}
        for _, s in ipairs(enabledSpots('crafter')) do
            if s.recipeId then set[s.recipeId] = true end
        end
        return set
    end

    local function stop(myGen, why)
        if why then notify('crafting route stopped: ' .. why, 8) end
        if myGen == gen then
            C.RouteOn = false
            pcall(function() if Toggles.RouteOn then Toggles.RouteOn:SetValue(false) end end)
        end
        setStatus('stopped: ' .. tostring(why or 'switched off'), true)
    end

    ----------------------------------------------------------------
    -- take the ingredients out of the supply spots (every storage box around each spot is searched)
    local function fetchSupply(myGen, need)      -- need = { { ids = {..}, qty = n }, ... }
        local spotsS = enabledSpots('supply')
        if #spotsS == 0 then return false, 'no supply spot recorded' end
        local missing = {}
        for _, g in ipairs(need) do missing[#missing + 1] = { ids = g.ids, qty = g.qty } end
        local function anyLeft()
            for _, g in ipairs(missing) do if g.qty > 0 then return true end end
            return false
        end
        for _, b in ipairs(spotsS) do
            if not anyLeft() then break end
            local bpos = Vector3.new(b.x, b.y, b.z)
            local boxes = findContainers(bpos, 'supply', nil, b.cid)
            if #boxes > 0 then
                setStatus('walking to ' .. b.name)
                local arrived = travel(myGen, bpos, 3)
                if not gate(myGen) then return false end
                for _, entry in ipairs(boxes) do
                    if not anyLeft() or not alive(myGen) then break end
                    local m = entry.m
                    if arrived or distTo(m) <= ACT_RANGE then
                        local s = ensureOpen(myGen, m)
                        if s then
                            for _, g in ipairs(missing) do
                                if g.qty > 0 then
                                    s = snap()
                                    local cap = s and s.cap or 0
                                    local wRoom = math.huge
                                    if cap > 0 then wRoom = cap * (C.RouteDepositAt / 100) - (s.weight or 0) end
                                    local unitW = 0
                                    for _, id in ipairs(g.ids) do
                                        local d = ItemDefs.get(id)
                                        if d and (d.weight or 0) > 0 then unitW = math.max(unitW, d.weight) end
                                    end
                                    local allowed = g.qty
                                    if unitW > 0 then allowed = math.min(allowed, math.max(0, math.floor(wRoom / unitW))) end
                                    local here = 0
                                    for _, id in ipairs(g.ids) do here += sumEntries(s.ext.entries, id) end
                                    allowed = math.min(allowed, here)
                                    if allowed > 0 then
                                        setStatus(('taking %d %s from %s'):format(allowed, itemName(g.ids[1]), b.name))
                                        local before = 0
                                        for _, id in ipairs(g.ids) do before += sumEntries(snap().c.inv, id) end
                                        local moved = transfer(myGen, 'ext', 'inv', g.ids, allowed)
                                        waitFor(myGen, function()
                                            local s2, n = snap(), 0
                                            if not s2 then return false end
                                            for _, id in ipairs(g.ids) do n += sumEntries(s2.c.inv, id) end
                                            return n >= before + moved
                                        end, 4)
                                        g.qty -= moved
                                    end
                                end
                            end
                            closeBox()
                        end
                    end
                end
            end
        end
        local short = {}
        for _, g in ipairs(missing) do if g.qty > 0 then short[#short + 1] = itemName(g.ids[1]) end end
        if #short > 0 then return false, table.concat(short, ', '), missing end
        return true
    end

    -- put every crafted output from the inventory into the output spots (next box when one is full)
    local depositBlocked = {}     -- [itemId] = time until which a failed item is not retried (unless the pack is heavy)
    local function depositOutputs(myGen, setOverride, force)
        local set = setOverride or outputIdSet()
        local s = snap()
        if not s or not s.c then return true end
        local carry = {}
        for id in pairs(set) do
            if sumEntries(s.c.inv, id) > 0 and (force or os.clock() >= (depositBlocked[id] or 0)) then carry[#carry + 1] = id end
        end
        if #carry == 0 then return true end
        local spotsO = enabledSpots('output')
        if #spotsO == 0 then return setOverride == nil end           -- nothing recorded: keep them
        local function left()
            local s3, n = snap(), 0
            for _, id in ipairs(carry) do n += sumEntries(s3 and s3.c.inv, id) end
            return n
        end
        for _, b in ipairs(spotsO) do
            if left() == 0 then return true end
            local mine = carry
            if type(b.accepts) == 'table' and #b.accepts > 0 then
                mine = {}
                local ok = {}
                for _, a in ipairs(b.accepts) do ok[a] = true end
                for _, id in ipairs(carry) do if ok[id] then mine[#mine + 1] = id end end
            else
                -- an output without a filter must not swallow what a filtered box (a forge, say) is meant for
                mine = {}
                local claimed = {}
                for _, o in ipairs(spotsO) do
                    if type(o.accepts) == 'table' then for _, a in ipairs(o.accepts) do claimed[a] = true end end
                end
                for _, id in ipairs(carry) do if not claimed[id] then mine[#mine + 1] = id end end
            end
            if #mine == 0 then continue end
            local bpos = Vector3.new(b.x, b.y, b.z)
            local boxes = findContainers(bpos, 'output', nil, b.cid)
            do   -- the output box is a dedicated one: only the recorded box (or the nearest if it is gone)
                local only = {}
                for _, e in ipairs(boxes) do
                    if e.m:GetAttribute('ContainerId') == b.cid then only[1] = e end
                end
                boxes = only[1] and only or { boxes[1] }
                if not boxes[1] then boxes = {} end
            end
            if #boxes > 0 then
                setStatus('walking to ' .. b.name)
                local arrived = travel(myGen, bpos, 3)
                if not gate(myGen) then return false end
                for _, entry in ipairs(boxes) do
                    if left() == 0 or not alive(myGen) then break end
                    local m = entry.m
                    if arrived or distTo(m) <= ACT_RANGE then
                        local s2 = ensureOpen(myGen, m)
                        if s2 then
                            for _, id in ipairs(mine) do
                                local have = sumEntries(snap().c.inv, id)
                                if have > 0 then
                                    setStatus(('storing %d %s in %s'):format(have, itemName(id), b.name))
                                    local moved = transfer(myGen, 'inv', 'ext', { id }, have)
                                    waitFor(myGen, function()
                                        return sumEntries((snap() or s2).c.inv, id) <= have - moved
                                    end, 4)
                                end
                            end
                            closeBox()
                        end
                    end
                end
            end
        end
        if left() == 0 then return true end
        local names = {}
        do
            local s4 = snap()
            for _, id in ipairs(carry) do
                if sumEntries(s4 and s4.c.inv, id) > 0 then
                    names[#names + 1] = itemName(id)
                    depositBlocked[id] = os.clock() + 600      -- do not walk back to the boxes for this item every pass
                end
            end
        end
        return false, ('no output box could take %s (full, out of reach, or a single-slot box that already holds another item: record one more Output box for it)')
            :format(#names > 0 and table.concat(names, ', ') or 'the output')
    end

    ----------------------------------------------------------------
    -- recipe resolver: an ingredient that is missing but craftable is made first
    local serviceCrafter
    local subBudget = 0

    local function pickSub(ids)
        for _, id in ipairs(ids) do
            local sr = CraftDefs.recipe(id)
            if sr and sr.supported ~= false and type(sr.ingredients) == 'table' and #sr.ingredients > 0 then
                local byHand, spotFor = false, nil
                for _, st in ipairs(sr.stations or {}) do
                    if st == 'player_inventory' then byHand = true end
                end
                if not byHand then
                    for _, c in ipairs(enabledSpots('crafter')) do
                        for _, st in ipairs(sr.stations or {}) do
                            if st == c.struct and not spotFor then spotFor = c end
                        end
                    end
                end
                if byHand or spotFor then return sr, spotFor, byHand end
            end
        end
        return nil
    end

    local craftSub

    -- makes sure `crafts` crafts of recipe sr worth of ingredients are in the inventory (supply box first, then deeper crafting)
    local function provide(myGen, sr, crafts, depth, struct)
        local groups = groupsFor(sr, struct)
        local s = snap()
        local deficit = {}
        for _, g in ipairs(groups) do
            local short = math.max(1, g.qty or 1) * crafts - sumGroup(s and s.c.inv, g.ids or {})
            if short > 0 then deficit[#deficit + 1] = { ids = g.ids or {}, qty = short } end
        end
        if #deficit == 0 then return true end
        if #enabledSpots('supply') > 0 then
            local _, _, miss = fetchSupply(myGen, deficit)
            deficit = {}
            for _, g in ipairs(miss or {}) do if g.qty > 0 then deficit[#deficit + 1] = g end end
        end
        for _, g in ipairs(deficit) do
            local sub, sf, bh = pickSub(g.ids)
            if not sub then return false, 'no ' .. itemName(g.ids[1]) .. ' in the supply box and it cannot be crafted here' end
            local ok, why = craftSub(myGen, sub, math.ceil(g.qty / math.max(1, sub.outputQty or 1)), depth + 1, sf, bh)
            if not ok then return false, why end
        end
        return true
    end

    craftSub = function(myGen, sr, crafts, depth, spotFor, byHand)
        subBudget += 1
        if subBudget > 12 or depth > 3 then return false, 'the recipe chain is too deep' end
        local made = crafts * math.max(1, sr.outputQty or 1)
        setStatus(('plan: first make %d %s'):format(made, itemName(sr.id)))
        local s0 = snap()
        local before = sumEntries(s0 and s0.c.inv, sr.id)
        if byHand then
            local ok, why = provide(myGen, sr, crafts, depth, 'player_inventory')
            if not ok then return false, why end
            if not gate(myGen) then return false, 'stopped' end
            netFire('Craft', 'inv', sr.id, crafts)
            trace(('Craft inv %s x%d'):format(sr.id, crafts))
            local done = waitFor(myGen, function()
                return sumEntries((snap() or s0).c.inv, sr.id) >= before + made
            end, (sr.craftTime or 5) * crafts + 20)
            if not done then return false, 'hand crafting ' .. itemName(sr.id) .. ' did not finish' end
            return true
        end
        local vs = {
            id = spotFor.id, name = spotFor.name, kind = 'crafter', on = true,
            x = spotFor.x, y = spotFor.y, z = spotFor.z, cid = spotFor.cid, struct = spotFor.struct,
            recipeId = sr.id, amount = math.min(100, crafts), once = true,
        }
        local t0 = os.clock()
        while alive(myGen) and os.clock() - t0 < 300 do
            local res, msg = serviceCrafter(myGen, vs, depth)
            if res == 'done' then ready[spotFor.id] = 0 return true end
            if res ~= 'ok' and res ~= 'busy' then return false, msg or ('could not use ' .. spotFor.name) end
            local until_ = os.clock() + 3
            while alive(myGen) and os.clock() < until_ do
                setStatus(('plan: waiting for %s to make %s'):format(spotFor.name, itemName(sr.id)))
                if pauseReason() then break end
                task.wait(0.5)
            end
            if not gate(myGen) then return false, 'stopped' end
        end
        return false, 'timed out making ' .. itemName(sr.id)
    end

    ----------------------------------------------------------------
    -- one visit to one crafter. returns 'ok' | 'busy' | 'skip' | 'stop', message
    serviceCrafter = function(myGen, spot, depth)
        depth = depth or 0
        if depth == 0 then subBudget = 0 end
        local r = spot.recipeId and CraftDefs.recipe(spot.recipeId)
        if not r then return 'skip', spot.name .. ' has no recipe set' end
        local pos = Vector3.new(spot.x, spot.y, spot.z)
        local m = findContainer(pos, 'crafter', spot.struct, spot.cid)
        if not m then return 'skip', spot.name .. ': no station found at that spot' end
        local id = m:GetAttribute('ContainerId')
        if m:GetAttribute('StationOn') == false or m:GetAttribute('Powered') == false then
            ready[spot.id] = os.clock() + 20
            return 'skip', spot.name .. ' is off or unpowered'
        end
        setStatus('walking to ' .. spot.name)
        if not travel(myGen, pos, 3) and distTo(m) > ACT_RANGE then return 'skip', spot.name .. ': could not walk there' end
        if not gate(myGen) then return 'stop' end

        local struct = m:GetAttribute('StructId')
        local groups = groupsFor(r, struct)
        local want = C.RouteCraftMax and 100 or math.clamp(spot.amount or 1, 1, 100)
        local attempt = 0
        while alive(myGen) do
            attempt += 1
            local s, why = ensureOpen(myGen, m)
            if not s then return 'skip', spot.name .. ': ' .. tostring(why) end
            waitFor(myGen, function()
                return lastSync and lastSync.station and lastSync.station.id == id
            end, 2.5)
            local st = lastSync and lastSync.station and lastSync.station.id == id and lastSync.station or nil
            local jobs = st and st.jobs or {}
            local unknown = st == nil
            if unknown then
                -- no queue report for this station: trust the station's own progress attribute and our last queue time
                local prog = tonumber(m:GetAttribute('StationProgress')) or 0
                if prog > 0 or os.clock() < (ready[spot.id] or 0) then jobs = { { t = 5, e = 0, x = 1 } } end
            end

            trace(('visit %s open=%s sync=%s jobs=%d entries=%d'):format(spot.name, tostring(id), tostring(not unknown), #jobs, (function() local n = 0 for _ in pairs(s.ext.entries) do n += 1 end return n end)()))
            -- 1) collect finished output
            local have = sumEntries(s.ext.entries, r.id)
            if have > 0 then
                setStatus(('collecting %d %s at %s'):format(have, itemName(r.id), spot.name))
                local moved = transfer(myGen, 'ext', 'inv', { r.id }, have)
                if moved > 0 then
                    waitFor(myGen, function()
                        local s2 = snap()
                        return s2 and s2.ext and s2.ext.id == id and sumEntries(s2.ext.entries, r.id) <= have - moved
                    end, 3)
                    stats.total += moved
                    stats.per[r.id] = (stats.per[r.id] or 0) + moved
                end
            end

            if #jobs == 0 and spot.once and spot._queued then
                closeBox()
                return 'done'
            end

            -- 2) still working: move on to the next crafter
            if #jobs > 0 then
                local remaining = 0
                for _, j in ipairs(jobs) do
                    if type(j) == 'table' and type(j.t) == 'number' then
                        remaining += math.max(0, (j.t or 0) - (j.e or 0)) / math.max(0.1, tonumber(j.x) or 1)
                    end
                end
                ready[spot.id] = os.clock() + math.clamp(remaining, 3, 120)
                closeBox()
                return 'busy'
            end

            -- 3) ingredients: how many crafts can the station + inventory cover?
            s = snap()
            local canDo = want
            local needs = {}
            for _, g in ipairs(groups) do
                local ids = g.ids or {}
                local qty = math.max(1, g.qty or 1)
                local inStation = sumGroup(s.ext.entries, ids)
                local inInv = sumGroup(s.c.inv, ids)
                canDo = math.min(canDo, math.floor((inStation + inInv) / qty))
                needs[#needs + 1] = { ids = ids, qty = qty }
            end
            if canDo < want and attempt == 1 then
                -- restock from the supply box and craft what cannot be taken from it, then come back
                local deficit, stationHave = {}, {}
                for gi, g in ipairs(needs) do
                    stationHave[gi] = sumGroup(s.ext.entries, g.ids)
                    local inInv = sumGroup(s.c.inv, g.ids)
                    local short = g.qty * want - stationHave[gi] - inInv
                    if short > 0 then deficit[#deficit + 1] = { ids = g.ids, qty = short } end
                end
                closeBox()
                if (snap() or { weight = 0, cap = 1 }).weight >= (snap() or { cap = 1 }).cap * (C.RouteDepositAt / 100) then
                    local okd, whyd = depositOutputs(myGen, nil, true)
                    if not okd then return 'stop', whyd end
                end
                if #enabledSpots('supply') > 0 and #deficit > 0 then
                    setStatus('fetching ingredients for ' .. spot.name)
                    fetchSupply(myGen, deficit)
                end
                if not alive(myGen) then return 'stop' end
                local s3 = snap()
                if s3 and depth < 3 then
                    for gi, g in ipairs(needs) do
                        local short = g.qty * want - stationHave[gi] - sumGroup(s3.c.inv, g.ids)
                        if short > 0 then
                            local sub, sf, bh = pickSub(g.ids)
                            if sub then
                                local okc, whyc = craftSub(myGen, sub, math.ceil(short / math.max(1, sub.outputQty or 1)), depth + 1, sf, bh)
                                if not okc then
                                    return 'stop', ('%s: could not make %s (%s)'):format(spot.name, itemName(sub.id), tostring(whyc))
                                end
                                s3 = snap() or s3
                            end
                        end
                    end
                end
                if not alive(myGen) then return 'stop' end
                if not travel(myGen, pos, 3) and distTo(m) > ACT_RANGE then return 'skip', spot.name .. ': could not walk back' end
                if not gate(myGen) then return 'stop' end
            else
                if canDo < 1 then
                    closeBox()
                    local lack = {}
                    for _, g in ipairs(needs) do
                        if sumGroup(s.ext.entries, g.ids) + sumGroup(s.c.inv, g.ids) < g.qty then lack[#lack + 1] = itemName(g.ids[1]) end
                    end
                    return 'stop', ('out of %s for %s (supply box empty or none recorded)'):format(table.concat(lack, ', '), recipeName(r.id))
                end
                -- load what the station is missing
                for _, g in ipairs(needs) do
                    local deficit = g.qty * canDo - sumGroup(s.ext.entries, g.ids)
                    if deficit > 0 then
                        setStatus(('loading %s into %s'):format(itemName(g.ids[1]), spot.name))
                        local moved, whyt = transfer(myGen, 'inv', 'ext', g.ids, deficit)
                        if moved < deficit then
                            closeBox()
                            return 'stop', ('%s: could not load %s (%s)'):format(spot.name, itemName(g.ids[1]), tostring(whyt or 'refused'))
                        end
                    end
                end
                -- wait until the station shows them, then queue
                waitFor(myGen, function()
                    local s2 = snap()
                    if not (s2 and s2.ext and s2.ext.id == id) then return false end
                    for _, g in ipairs(needs) do
                        if sumGroup(s2.ext.entries, g.ids) < g.qty * canDo then return false end
                    end
                    return true
                end, 4)
                setStatus(('crafting %s x%d at %s'):format(recipeName(r.id), canDo, spot.name))
                netFire('Craft', 'ext', r.id, canDo)
                trace(('Craft ext %s x%d at %s'):format(r.id, canDo, spot.name))
                D.craftsQueued = (D.craftsQueued or 0) + canDo
                spot._queued = true
                local okq = waitFor(myGen, function()
                    return lastSync and lastSync.station and lastSync.station.id == id
                        and type(lastSync.station.jobs) == 'table' and #lastSync.station.jobs > 0
                end, 3.5)
                ready[spot.id] = os.clock() + (okq and 8 or 15)
                if not okq then log('WARN', 'route: craft at ' .. spot.name .. ' not confirmed by CraftSync') end
                task.wait(0.35)
                closeBox()
                return 'ok'
            end
        end
        return 'stop'
    end

    ----------------------------------------------------------------
    -- main loop
    local function runRoute(myGen)
        local errors = 0
        local warnedNoOutput = false
        local depositRetryAt = 0
        setStatus('starting', true)
        while alive(myGen) do
            local ok, err = pcall(function()
                if not gate(myGen) then return end
                local crafters = enabledSpots('crafter')
                if #crafters == 0 then return stop(myGen, 'no crafter spot is switched on (record one and set its recipe)') end
                if #enabledSpots('output') == 0 and not warnedNoOutput then
                    warnedNoOutput = true
                    notify('crafting route: no output box recorded, crafted items stay in your inventory', 6)
                end
                local did = false
                local nextReady
                for _, spot in ipairs(crafters) do
                    if not alive(myGen) then return end
                    local due = (ready[spot.id] or 0) <= os.clock()
                    if due then
                        local res, msg = serviceCrafter(myGen, spot)
                        if res == 'stop' then
                            closeBox()
                            if msg then return stop(myGen, msg) end
                            return
                        elseif res == 'skip' then
                            ready[spot.id] = os.clock() + 15
                            if msg then notify('crafting route: ' .. msg, 5) end
                        else
                            did = true
                        end
                    end
                    if ready[spot.id] and (not nextReady or ready[spot.id] < nextReady) then nextReady = ready[spot.id] end
                end
                -- stash finished output when the pack is getting heavy or after a full pass
                local s = snap()
                if s and s.c and #enabledSpots('output') > 0 then
                    local carried = 0
                    local heavy = (s.cap or 0) > 0 and (s.weight or 0) >= s.cap * (C.RouteDepositAt / 100)
                    for id in pairs(outputIdSet()) do
                        if heavy or os.clock() >= (depositBlocked[id] or 0) then carried += sumEntries(s.c.inv, id) end
                    end
                    if carried > 0 and (heavy or did) and os.clock() >= depositRetryAt then
                        local okd, whyd = depositOutputs(myGen, nil, heavy)
                        if not okd then
                            if heavy then return stop(myGen, whyd) end
                            -- not heavy yet: keep crafting and try again later instead of stopping the whole route
                            depositRetryAt = os.clock() + 180
                            notify('crafting route: ' .. whyd, 8)
                        end
                    end
                end
                -- sleep until the next station is due
                local waitUntil = nextReady or (os.clock() + 5)
                while alive(myGen) and os.clock() < waitUntil do
                    if pauseReason() then break end
                    setStatus(('all crafters busy, next check in %d s'):format(math.max(0, math.ceil(waitUntil - os.clock()))))
                    task.wait(0.5)
                end
            end)
            if ok then errors = 0 else
                errors += 1
                log('ERROR', 'route: ' .. tostring(err))
                D.errors = (D.errors or 0) + 1
                if errors >= 3 then stop(myGen, 'repeated errors, see the log') break end
                task.wait(1)
            end
            task.wait(0.1)
        end
        pcall(closeBox)
        F.cancelWalk()
        if myGen == gen then setStatus('idle', true) end
    end

    function F.routeSet(on)
        gen += 1
        paused = false
        if on then
            if #spots == 0 then
                notify('crafting route: record at least one crafter spot first', 6)
            end
            local myGen = gen
            F.routeFleeing = nil
            task.spawn(function()
                while alive(myGen) do
                    task.wait(1)
                    local thr = C.RouteFleeHp or 0
                    if thr > 0 and not F.routeFleeing then
                        local function hpPct()
                            local hp, mx = player:GetAttribute('Health'), player:GetAttribute('MaxHealth')
                            if type(hp) ~= 'number' or type(mx) ~= 'number' then
                                local _, h = me()
                                if not h then return nil end
                                hp, mx = h.Health, h.MaxHealth
                            end
                            if not mx or mx <= 0 then return nil end
                            return hp / mx * 100
                        end
                        local pct = hpPct()
                        local safe = enabledSpots('safe')[1]
                        if pct and pct > 0 and pct < thr and safe then
                            F.routeFleeing = ('HP %d%%'):format(pct)
                            F.cancelWalk()
                            travel(myGen, Vector3.new(safe.x, safe.y, safe.z), 3, true)
                            local t0 = os.clock()
                            while alive(myGen) and os.clock() - t0 < 180 do
                                local q = hpPct()
                                if q and q >= math.min(95, thr + 40) then break end
                                task.wait(1)
                            end
                            F.routeFleeing = nil
                        end
                    end
                end
                F.routeFleeing = nil
            end)
            task.spawn(function()
                local ok, err = pcall(runRoute, myGen)
                if not ok then log('ERROR', 'route fatal: ' .. tostring(err)) end
            end)
        else
            F.cancelWalk()
            task.spawn(function() pcall(closeBox) end)
            setStatus('idle', true)
        end
    end


    ----------------------------------------------------------------
    -- AUTO FARM: nearest chosen resource node, walked to in small steps, harvested with the Harvest request
    local HarvestMath
    pcall(function() HarvestMath = require(RS.BadWave.Shared.HarvestMath) end)
    local farmStatusAt = 0
    local function farmStatus(text, force)
        F.farmStatus = text
        local now = os.clock()
        if force or now - farmStatusAt > 0.4 then
            farmStatusAt = now
            pcall(function() if F.farmStatusLabel then F.farmStatusLabel:SetText('status: ' .. text) end end)
        end
    end

    local function farmNodes()
        local want = {}
        local picked = Options.FarmTypes and Options.FarmTypes.Value or {}
        for _, g in ipairs(F.resGroups) do
            if picked[g.label] then for _, t in ipairs(g.types) do want[t] = true end end
        end
        return want
    end

    local function nodePos(d)
        local ok, p = pcall(function() return d:IsA('Model') and d:GetPivot().Position or d.Position end)
        return ok and p or nil
    end

    local function runFarm(tag)
        local failed = {}
        local curSpot, spotIdx, emptyPasses = nil, 0, 0
        local nextVisit, spotFail = {}, {}
        farmStatus('starting', true)
        local want = farmNodes()
        if next(want) == nil and not C.FarmUseSpots then
            C.AutoFarm = false
            pcall(function() Toggles.AutoFarm:SetValue(false) end)
            notify('auto farm: tick at least one resource type first', 5)
            return
        end
        while alive(tag) do
            local ok, err = pcall(function()
                if not gate(tag) then return end
                local s = snap()
                if s and (s.cap or 0) > 0 and (s.weight or 0) >= s.cap * (C.RouteDepositAt / 100) then
                    if C.FarmUnload then
                        local set = {}
                        local keep = F.farmKeepSet()
                        for _, it in pairs(s.c.inv) do
                            if type(it) == 'table' and type(it.i) == 'string' and it.i:sub(1, 4) == 'res.' and not keep[it.i] then set[it.i] = true end
                        end
                        local okd, whyd = depositOutputs(tag, set)
                        if not okd then
                            notify('auto farm stopped: ' .. tostring(whyd or 'no output box recorded and the pack is heavy'), 8)
                            C.AutoFarm = false
                            pcall(function() Toggles.AutoFarm:SetValue(false) end)
                        end
                    else
                        notify('auto farm stopped: the pack is heavy', 8)
                        C.AutoFarm = false
                        pcall(function() Toggles.AutoFarm:SetValue(false) end)
                    end
                    return
                end
                local _, _, root = me()
                if not root then task.wait(1) return end
                local center, range, wantNow = nil, C.FarmRange, want
                if C.FarmUseSpots then
                    local list = enabledSpots('farm')
                    if #list == 0 then
                        notify('auto farm: record a Farm spot first (Spot type = Farm spot, stand where the resources are)', 8)
                        C.AutoFarm = false
                        pcall(function() Toggles.AutoFarm:SetValue(false) end)
                        return
                    end
                    if not curSpot then
                        local pick
                        for _ = 1, #list do
                            spotIdx = spotIdx % #list + 1
                            local c = list[spotIdx]
                            if os.clock() >= (nextVisit[c.id] or 0) and os.clock() >= (spotFail[c.id] or 0) then pick = c break end
                        end
                        if not pick then
                            farmStatus('all farm spots are resting, waiting for the nodes to come back')
                            task.wait(2)
                            return
                        end
                        if pick.mode == 'Tame' then
                            local okT, whyT = F.farmTameSpot(tag, pick)
                            if not alive(tag) then return end
                            nextVisit[pick.id] = os.clock() + (C.FarmRestWait or 25)
                            if not okT then
                                spotFail[pick.id] = os.clock() + 120
                                farmStatus('tame spot "' .. tostring(pick.name) .. '" skipped: ' .. tostring(whyT))
                            end
                            return
                        end
                        curSpot, emptyPasses = pick, 0
                        farmStatus('going to farm spot "' .. tostring(pick.name) .. '"')
                        local okT = travel(tag, Vector3.new(pick.x, pick.y, pick.z), 6)
                        if not alive(tag) then return end
                        if not okT then
                            spotFail[pick.id] = os.clock() + 90
                            curSpot = nil
                            farmStatus('could not reach "' .. tostring(pick.name) .. '"')
                            return
                        end
                    end
                    center = Vector3.new(curSpot.x, curSpot.y, curSpot.z)
                    range = curSpot.radius or 60
                    wantNow = {}
                    for _, label in ipairs(curSpot.types or {}) do
                        for _, g in ipairs(F.resGroups) do
                            if g.label == label then for _, t in ipairs(g.types) do wantNow[t] = true end end
                        end
                    end
                end
                -- nearest alive node of a ticked type
                local best, bestD, bestId
                for model, ty in pairs(F.resNodes or {}) do
                    if wantNow[ty] and model.Parent and model:GetAttribute('Alive') ~= false then
                        local id = model:GetAttribute('NodeId')
                        if type(id) == 'number' and (failed[id] or 0) < os.clock() then
                            local p = nodePos(model)
                            if p then
                                local d = (p - root.Position).Magnitude
                                local dc = (p - (center or root.Position)).Magnitude
                                if dc <= range and (not bestD or d < bestD) then best, bestD, bestId = model, d, id end
                            end
                        end
                    end
                end
                if not best then
                    if curSpot then
                        emptyPasses += 1
                        farmStatus(('farm spot "%s": nothing left in range (%d/3)'):format(tostring(curSpot.name), emptyPasses))
                        task.wait(1)
                        if emptyPasses >= 3 then
                            local doneSpot = curSpot
                            curSpot = nil
                            nextVisit[doneSpot.id] = os.clock() + (C.FarmRestWait or 25)
                            D.farmSpotsDone = (D.farmSpotsDone or 0) + 1
                            if C.FarmPutAway then
                                local s2 = snap()
                                local keep = F.farmKeepSet()
                                local set = {}
                                for _, it in pairs(s2 and s2.c and s2.c.inv or {}) do
                                    if type(it) == 'table' and type(it.i) == 'string' and it.i:sub(1, 4) == 'res.' and not keep[it.i] then set[it.i] = true end
                                end
                                if next(set) ~= nil then
                                    farmStatus('putting the haul away')
                                    local okd, whyd = depositOutputs(tag, set, true)
                                    if not okd then notify('farm put-away: ' .. tostring(whyd), 8) end
                                end
                            end
                        end
                        return
                    end
                    farmStatus('no ticked resource within ' .. C.FarmRange .. ' studs (the game only loads nearby nodes)')
                    task.wait(1.5)
                    return
                end
                emptyPasses = 0
                local ty = F.resNodes[best]
                local name = (F.resGroupOfType[ty] and F.resGroupOfType[ty].label) or ty
                farmStatus(('walking to %s (%d studs)'):format(name, bestD))
                local p = nodePos(best)
                local arrived = travel(tag, Vector3.new(p.X, root.Position.Y, p.Z), 4)
                if not alive(tag) then return end
                local _, _, r2 = me()
                if not r2 or not p or (p - r2.Position).Magnitude > 14 then
                    failed[bestId] = os.clock() + 60
                    return
                end
                if not gate(tag) then return end
                local isPick = HarvestMath and HarvestMath.PICK_TYPES and HarvestMath.PICK_TYPES[ty] == true
                local hits, startHealth = 0, best:GetAttribute('Health')
                local t0, lastChange = os.clock(), os.clock()
                local lastHealth = startHealth
                while alive(tag) and best.Parent and best:GetAttribute('Alive') ~= false and os.clock() - t0 < 40 do
                    if pauseReason() then break end
                    farmStatus(('harvesting %s, hit %d'):format(name, hits))
                    netFire('Harvest', bestId, isPick)
                    hits += 1
                    D.farmHits = (D.farmHits or 0) + 1
                    task.wait(isPick and 0.6 or 0.45)
                    local h = best:GetAttribute('Health')
                    if h ~= lastHealth then lastHealth, lastChange = h, os.clock() end
                    if isPick and hits >= 3 then break end
                    if os.clock() - lastChange > 6 then break end    -- nothing happens: wrong tool or out of reach
                end
                if best.Parent and best:GetAttribute('Alive') ~= false then
                    failed[bestId] = os.clock() + 120
                    log('WARN', ('farm: %s %d gave no result after %d hits (tool or range?)'):format(tostring(ty), bestId, hits))
                else
                    D.farmDone = (D.farmDone or 0) + 1
                end
            end)
            if not ok then
                log('ERROR', 'farm: ' .. tostring(err))
                task.wait(2)
            end
            task.wait(0.1)
        end
        F.cancelWalk()
        farmStatus('idle', true)
    end

    function F.farmSet(on)
        farmTag = on and {} or nil
        if on then
            local tag = farmTag
            task.spawn(function() local ok, e = pcall(runFarm, tag) if not ok then log('ERROR', 'farm fatal: ' .. tostring(e)) end end)
        else
            F.cancelWalk()
            farmStatus('idle', true)
        end
    end

    ----------------------------------------------------------------
    -- spot editing (UI buttons)
    function F.routeRecord()
        local _, _, root = me()
        if not root then return notify('no character', 3) end
        local kind = KIND_OF[Options.SpotKind and Options.SpotKind.Value or 'Crafter'] or 'crafter'
        local m = nil
        if kind ~= 'safe' and kind ~= 'farm' then m = findContainer(root.Position, kind, nil, nil) end
        if kind ~= 'safe' and kind ~= 'farm' and not m then
            return notify(kind == 'crafter' and 'no crafting station within 12 studs, stand next to it'
                or 'no storage box within 12 studs, stand next to it', 5)
        end
        local name = tostring(Options.SpotName and Options.SpotName.Value or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if name == '' then name = ({ crafter = 'Crafter', supply = 'Supply', output = 'Output', safe = 'Safe', farm = 'Farm' })[kind] .. ' ' .. nextId end
        local p = root.Position
        local s = {
            id = nextId, name = name, kind = kind, on = true,
            x = p.X, y = p.Y, z = p.Z,
            cid = m and m:GetAttribute('ContainerId') or nil,
            struct = kind == 'crafter' and m and m:GetAttribute('StructId') or nil,
        }
        if kind == 'crafter' then
            local lbl = Options.CraftRecipe and Options.CraftRecipe.Value
            local r = lbl and F.recipeByLabel[lbl]
            if r then s.recipeId, s.amount = r.id, C.RouteAmount end
        end
        if kind == 'farm' then
            s.mode = C.FarmMode or 'Player'
            s.radius = C.FarmSpotRadius or 60
            s.types = {}
            for label, on in pairs(Options.FarmTypes and Options.FarmTypes.Value or {}) do if on then s.types[#s.types + 1] = label end end
            table.sort(s.types)
            if #s.types == 0 then return notify('tick at least one resource under "Farm these" first, then record the farm spot', 6) end
        elseif kind == 'output' then
            s.accepts = {}
            for label, on in pairs(Options.OutputAccepts and Options.OutputAccepts.Value or {}) do if on then s.accepts[#s.accepts + 1] = F.acceptIds[label] end end
            table.sort(s.accepts)
        end
        nextId += 1
        table.insert(spots, s)
        selectedId = s.id
        saveSpots()
        F.routeRefresh()
        notify(('recorded %s "%s" at %d, %d, %d (%s)'):format(kind, name, p.X, p.Y, p.Z, m and tostring(m.Name) or 'no box needed'), 5)
    end

    function F.routeDelete()
        local s, i = selectedSpot()
        if not s then return notify('select a spot first', 3) end
        table.remove(spots, i)
        ready[s.id] = nil
        selectedId = nil
        saveSpots(); F.routeRefresh()
    end

    function F.routeRename()
        local s = selectedSpot()
        local name = tostring(Options.SpotName and Options.SpotName.Value or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if not s or name == '' then return notify('select a spot and type the new name first', 3) end
        s.name = name
        selectedId = s.id
        saveSpots(); F.routeRefresh()
    end

    function F.routeToggle()
        local s = selectedSpot()
        if not s then return notify('select a spot first', 3) end
        s.on = not s.on
        selectedId = s.id
        saveSpots(); F.routeRefresh()
    end

    function F.routeAssign()
        local s = selectedSpot()
        if not s or s.kind ~= 'crafter' then return notify('select a crafter spot first', 3) end
        local lbl = Options.CraftRecipe and Options.CraftRecipe.Value
        local r = lbl and F.recipeByLabel[lbl]
        if not r then return notify('pick a recipe in the Auto craft box first', 4) end
        local struct = s.struct
        local okAt = false
        for _, st in ipairs(r.stations or {}) do if st == struct then okAt = true end end
        if not okAt then
            notify(('%s cannot be crafted in a %s'):format(r.name or r.id, tostring(struct)), 6)
            return
        end
        s.recipeId, s.amount = r.id, C.RouteAmount
        selectedId = s.id
        saveSpots(); F.routeRefresh()
    end

    function F.routeMove(delta)
        local s, i = selectedSpot()
        if not s then return end
        local j = i + delta
        if j < 1 or j > #spots then return end
        spots[i], spots[j] = spots[j], spots[i]
        selectedId = s.id
        saveSpots(); F.routeRefresh()
    end

    function F.routeGoSafe()
        local safe = enabledSpots('safe')[1]
        if not safe then return notify('record a Safe spot first (spot type: Safe spot)', 4) end
        task.spawn(function()
            local ok = travel('free', Vector3.new(safe.x, safe.y, safe.z), 3, true)
            notify(ok and 'at the safe spot' or 'could not reach the safe spot', 3)
        end)
    end

    function F.routeWalkToSelected()
        local s = selectedSpot()
        if not s then return notify('select a spot first', 3) end
        task.spawn(function()
            local ok = travel('free', Vector3.new(s.x, s.y, s.z), 3)
            notify(ok and ('arrived at ' .. s.name) or 'could not get there', 3)
        end)
    end

    -- dependency tree of the selected crafter's recipe, shown in the status label
    function F.routePlan()
        local s = selectedSpot()
        if not s or s.kind ~= 'crafter' or not s.recipeId then return notify('select a crafter that has a recipe', 4) end
        local lines = {}
        local function walk(id, qty, depth, seen)
            local r = CraftDefs.recipe(id)
            if not r then return end
            local where = (r.stations and r.stations[1] or '?'):gsub('^struct%.', '')
            lines[#lines + 1] = ('%s%s x%d @%s'):format(('  '):rep(depth), itemName(id), qty, where)
            if depth >= 3 or seen[id] then return end
            seen[id] = true
            for _, g in ipairs(groupsFor(r, r.stations and r.stations[1])) do
                local need = math.max(1, g.qty or 1) * math.ceil(qty / math.max(1, r.outputQty or 1))
                local sub = g.ids and g.ids[1] and CraftDefs.recipe(g.ids[1])
                if sub and sub.ingredients and #sub.ingredients > 0 then
                    walk(g.ids[1], need, depth + 1, seen)
                else
                    lines[#lines + 1] = ('%s%s x%d (supply)'):format(('  '):rep(depth + 1), itemName(g.ids and g.ids[1] or '?'), need)
                end
            end
            seen[id] = nil
        end
        walk(s.recipeId, s.amount or 1, 0, {})
        setStatus('plan\n' .. table.concat(lines, '\n'), true)
    end

    function F.routeResetStats()
        stats.total = 0
        stats.per = {}
        setStatus(statusText, true)
    end

    F.routeTeardown = function()
        gen += 1
        farmTag = nil
        C.RouteOn = false
        F.cancelWalk()
        pcall(closeBox)
    end
    F.routeStats = stats
    F.routeSpots = spots

    if Net and Net.serverEvent then
        local okc, ev = pcall(Net.serverEvent, 'CraftSync')
        if okc and ev then
            connect(ev.OnClientEvent, function(p) if type(p) == 'table' then lastSync = p end end)
        end
    end

    loadSpots()
    -- the UI library can briefly refuse Instance access right after a fresh load from an executor thread; retry instead of dying
    if not pcall(F.routeRefresh) then
        task.spawn(function()
            for _ = 1, 8 do
                task.wait(2)
                if pcall(F.routeRefresh) then break end
            end
        end)
    end
end)()

--------------------------------------------------------------------
-- RESOURCE ESP: harvestable nodes (NodeType attribute), labels from a small pool
;(function()
    local END
    pcall(function() END = require(RS.BadWave.Shared.EnvNodeDefs) end)
    F.resNodes = setmetatable({}, { __mode = 'k' })    -- model -> NodeType
    local watched = {}
    local pool, used = {}, 0
    local colorCache, colorAt = {}, 0

    local function register(d)
        local ty = d:GetAttribute('NodeType')
        if typeof(ty) == 'string' and type(d:GetAttribute('NodeId')) == 'number' and F.resGroupOfType[ty] then
            F.resNodes[d] = ty
        end
    end

    local function watch(folder)
        if watched[folder] then return end
        watched[folder] = true
        task.spawn(function()
            local n = 0
            for _, d in ipairs(folder:GetDescendants()) do
                register(d)
                n += 1
                if n % 300 == 0 then task.wait() end
            end
        end)
        connect(folder.DescendantAdded, function(d) task.defer(register, d) end)
    end

    local function scanFolders()
        local names = { 'ResourceNodes', 'BadWaveCaves' }
        if END and type(END.NODE_FOLDERS) == 'table' then
            for _, n in ipairs(END.NODE_FOLDERS) do names[#names + 1] = n end
        end
        for _, n in ipairs(names) do
            local f = workspace:FindFirstChild(n)
            if f then watch(f) end
        end
        local lw = workspace:FindFirstChild('LastWaveMap')
        local bushes = lw and lw:FindFirstChild('Bushes')
        if bushes then watch(bushes) end
    end
    scanFolders()
    task.spawn(function()
        while running do task.wait(5) pcall(scanFolders) end    -- folders can appear later
    end)

    local function label(i)
        local l = pool[i]
        if not l then
            l = text(overlay, {
                Size = UDim2.fromOffset(160, 16), AnchorPoint = Vector2.new(0.5, 0.5),
                TextSize = 12, Font = FontBold, TextXAlignment = Enum.TextXAlignment.Center,
                TextWrapped = false, ZIndex = 2, Visible = false, TextStrokeTransparency = 0.5,
            })
            pool[i] = l
        end
        return l
    end

    local stepAt = 0
    local cand = {}
    local function step()
        local on = C.ResourceEsp and C.Enabled
        if not on then
            if used > 0 then for i = 1, used do pool[i].Visible = false end used = 0 end
            return
        end
        local now = os.clock()
        if now - stepAt < 0.066 then return end        -- about 15 updates a second
        stepAt = now
        local camera = workspace.CurrentCamera
        if not camera then return end
        if now - colorAt > 0.5 then
            colorAt = now
            for _, g in ipairs(F.resGroups) do
                local o = Options['ResCol_' .. g.key]
                colorCache[g.key] = o and o.Value or g.color
            end
        end
        local camPos = camera.CFrame.Position
        local maxD, n = C.ResourceMax, 0
        table.clear(cand)
        for model, ty in pairs(F.resNodes) do
            local g = F.resGroupOfType[ty]
            if g and C['ResOn_' .. g.key] and model.Parent and model:GetAttribute('Alive') ~= false then
                local ok, p = pcall(function() return model:IsA('Model') and model:GetPivot().Position or model.Position end)
                if ok then
                    local d = (p - camPos).Magnitude
                    if d <= maxD then
                        n += 1
                        local e = cand[n]
                        if not e then e = {}; cand[n] = e end
                        e.p, e.d, e.g, e.ty, e.m = p, d, g, ty, model
                    end
                end
            end
        end
        for i = #cand, n + 1, -1 do cand[i] = nil end
        table.sort(cand, function(a, b) return a.d < b.d end)
        local shown = 0
        for i = 1, math.min(n, C.ResourceMarkers) do
            local e = cand[i]
            local sp, vis = camera:WorldToViewportPoint(e.p)
            if vis and sp.Z > 0 then
                shown += 1
                local l = label(shown)
                local hp, mhp = e.m:GetAttribute('Health'), e.m:GetAttribute('MaxHealth')
                local extra = (type(hp) == 'number' and type(mhp) == 'number' and mhp > 0 and hp < mhp) and (' ' .. math.floor(hp / mhp * 100) .. '%') or ''
                l.Text = ('%s  %dm%s'):format(e.g.label, math.floor(e.d), extra)
                l.TextColor3 = colorCache[e.g.key] or e.g.color
                l.Position = UDim2.fromOffset(sp.X, sp.Y)
                l.Visible = true
            end
        end
        for i = shown + 1, used do pool[i].Visible = false end
        used = shown
    end
    connect(RunService.RenderStepped, step)
    F.resourceTeardown = function()
        for _, l in ipairs(pool) do pcall(function() l:Destroy() end) end
        table.clear(pool); used = 0
    end
    D.resourceCount = function() local n = 0 for _ in pairs(F.resNodes) do n += 1 end return n end
end)()

--------------------------------------------------------------------
-- RIDDEN DINOS: instant turn and speed through the shared ride simulation step
;(function()
    local RideMath, RideController
    pcall(function() RideMath = require(RS.BadWave.Shared.RideMath) end)
    pcall(function() RideController = require(RS.BadWave.Client.RideController) end)
    if not (RideMath and type(RideMath.step) == 'function') then
        F.mountAvailable = false
        return
    end
    F.mountAvailable = true
    local orig = RideMath.step
    local wrapper
    wrapper = function(st, input, def, dt, env)
        local force = D.mountForce
        if force and type(input) == 'table' then       -- measurement switch, off unless set through MNGO_DEBUG
            input = table.clone(input)
            input.fwd = force.fwd; input.side = force.side or 0
            if force.sprint ~= nil then input.sprint = force.sprint end
            if force.aimYaw then input.aimYaw = force.aimYaw end
        end
        if type(def) == 'table' and (C.MountInstantTurn or C.MountSpeed) then
            D.mountSteps = (D.mountSteps or 0) + 1
            local d2 = table.clone(def)
            if C.MountInstantTurn then
                d2.turnRate = 20000
                if d2.swimTurnRate then d2.swimTurnRate = 20000 end
            end
            if C.MountSpeed then
                local m = C.MountSpeedMult
                if type(d2.walk) == 'number' then d2.walk = d2.walk * m end
                if type(d2.sprint) == 'number' then d2.sprint = d2.sprint * m end
            end
            def = d2
        end
        return orig(st, input, def, dt, env)
    end
    RideMath.step = wrapper
    F.mountTeardown = function()
        if RideMath.step == wrapper then RideMath.step = orig end
    end
    -- watchdog: the ride state counts server corrections
    local lastCorr, lastAt = nil, 0
    F.mountWatch = function(now)
        if not RideController or now - lastAt < 0.5 then return end
        lastAt = now
        local ok, st = pcall(RideController.state)
        if not ok or type(st) ~= 'table' or not st.riding then lastCorr = nil return end
        local corr = tonumber(st.corrections) or 0
        if lastCorr ~= nil and corr > lastCorr then
            D.mountCorrections = (D.mountCorrections or 0) + (corr - lastCorr)
            if C.MountSpeed and C.MountSpeedMult > 1.02 then
                local nv = math.max(1, C.MountSpeedMult - 0.1)
                C.MountSpeedMult = nv
                pcall(function() Options.MountSpeedMult:SetValue(nv) end)
                notify(('mount speed lowered to %.2fx: the server corrected the ride'):format(nv), 5)
            elseif C.MountInstantTurn then
                C.MountInstantTurn = false
                pcall(function() Toggles.MountInstantTurn:SetValue(false) end)
                notify('mount instant turn switched off: the server corrected the ride', 6)
            end
        end
        lastCorr = corr
    end
end)()

--------------------------------------------------------------------
-- driver
local function featuresStep(dt)
    if not running then return end
    local now = os.clock()
    local char, hum, root = me()
    if char and hum and root and hum.Health > 0 then
        if C.AutoSprint or feat.sprintSent then protect('auto-sprint', stepAutoSprint, now, char, hum) end
        if C.NoFall then protect('no-fall', stepNoFall, hum, root) end
        if C.AntiKnockback and feat.kbChar ~= char then hookKnockback(char)
        elseif not C.AntiKnockback and feat.kbConn then hookKnockback(nil) end
        protect('walk-on-water', stepWalkOnWater, char, hum, root)
        if C.HighJump then protect('high-jump', stepHighJump, hum, root)
        elseif feat.jumpConn then feat.jumpConn:Disconnect(); feat.jumpConn = nil; feat.jumpHum = nil end
        protect('dash', stepDash, now, root)
        protect('instant-turn', stepInstantTurn, hum, root)
        protect('walker', stepWalk, dt, char, hum, root)
        protect('fc-tp', stepFcTp, dt, root)
    end
    if C.NoSandBlind then protect('sand-blind', stepSandBlind) end
    if C.AutoArmor then protect('auto-armor', stepAutoArmor, now) end
    protect('breeding', stepBreeding, now, root)
    protect('auto-craft', stepAutoCraft, now)
    protect('survival', stepSurvival, now)
    protect('desync', F.desyncStep, now)
    protect('pickup', F.pickupStep, now, root)
    if F.mountWatch and (C.MountSpeed or C.MountInstantTurn) then protect('mount-watch', F.mountWatch, now) end
end
connect(RunService.Heartbeat, featuresStep)

connect(playerGui.ChildAdded, function(g)
    if C.NoSandBlind and g.Name == 'BW_SandBlind' and g:IsA('ScreenGui') then
        task.defer(function() pcall(function() g.Enabled = false end) end)
    end
end)

F.featuresTeardown = function()
    pcall(F.mountTeardown)
    pcall(F.resourceTeardown)
    pcall(F.routeTeardown)
    pcall(F.desyncTeardown)
    pcall(function() RunService:UnbindFromRenderStep(AUTOWALK_BIND) end)
    finishFcTp()
    if feat.sprintSent then pcall(netFire, 'SetSprint', false); feat.sprintSent = false end
    if feat.kbConn then feat.kbConn:Disconnect(); feat.kbConn = nil end
    if feat.jumpConn then feat.jumpConn:Disconnect(); feat.jumpConn = nil end
    if feat.waterPlatform then pcall(function() feat.waterPlatform:Destroy() end); feat.waterPlatform = nil end
    local _, hum = me()
    if hum and feat.turnSaved ~= nil then pcall(function() hum.AutoRotate = feat.turnSaved end) end
    feat.turnSaved = nil
    if C.FpsCapOn then C.FpsCapOn = false; pcall(applyFpsCap) end
end
F.feat = feat
end -- V52 feature block

--==================================================================
--  GRAPHICS INI  (ARK-style tweaks — foliage, fog, shadows, water)
--==================================================================
local Lighting = game:GetService('Lighting')

-- Classification patterns, each a lowercase substring match against part name.
local GfxPatterns = {
    grass  = { 'grass','foliage','fern','weed','bush','shrub','plant','flower' },
    leaves = { 'leaf','leaves','canopy' },
    trees  = { 'tree','trunk','log','branch','palm' },
    rocks  = { 'rock','stone','boulder','pebble','ore','deposit' },
    water  = { 'water' },
}

-- Saved original state so each toggle is reversible.
--   parts[inst] = { trans = number, cast = bool }
--   lighting   = { fogEnd, fogStart, shadows, ambient, outdoorAmbient, brightness }
local Gfx = {
    parts = {},
    classified = setmetatable({}, { __mode = 'k' }), -- weak: inst -> category string
    lighting = {},
    terrainWater = nil,
    sweepDone = false,
    hookedAdded = false,
}

local function classifyGfx(inst)
    if not inst:IsA('BasePart') then return nil end
    local nm = string.lower(inst.Name)
    for cat, pats in pairs(GfxPatterns) do
        for _, p in ipairs(pats) do
            if string.find(nm, p, 1, true) then return cat end
        end
    end
    -- also catch material-based cases (grass/leafy base materials)
    if inst.Material == Enum.Material.Grass or inst.Material == Enum.Material.LeafyGrass then
        return 'grass'
    end
    return nil
end

local function gfxShouldHide(cat)
    if cat == 'grass'  then return C.GfxHideGrass  end
    if cat == 'leaves' then return C.GfxHideLeaves end
    if cat == 'trees'  then return C.GfxHideTrees  end
    if cat == 'rocks'  then return C.GfxHideRocks  end
    if cat == 'water'  then return C.GfxHideWater  end
    return false
end

local function applyGfxToPart(inst, cat)
    local hide = gfxShouldHide(cat)
    local saved = Gfx.parts[inst]
    if hide then
        if not saved then
            Gfx.parts[inst] = {
                trans = inst.Transparency,
                cast  = inst.CastShadow,
            }
        end
        pcall(function()
            inst.Transparency = 1
            inst.CastShadow   = false
        end)
    elseif saved then
        pcall(function()
            inst.Transparency = saved.trans
            inst.CastShadow   = saved.cast
        end)
        Gfx.parts[inst] = nil
    end
end

local function gfxSweep()
    if Gfx.sweepDone then return end
    Gfx.sweepDone = true
    task.spawn(function()
        local list = workspace:GetDescendants()
        local i = 1
        while running and i <= #list do
            local last = math.min(i + 199, #list)
            for j = i, last do
                protect('gfxClassify', function()
                    local inst = list[j]
                    local cat = classifyGfx(inst)
                    if cat then
                        Gfx.classified[inst] = cat
                        applyGfxToPart(inst, cat)
                    end
                end)
            end
            i = last + 1
            RunService.Heartbeat:Wait()
        end
    end)
end

local function gfxReapplyAll()
    for inst, cat in pairs(Gfx.classified) do
        if inst.Parent then applyGfxToPart(inst, cat) end
    end
end

-- The game's LightingController (and cave scripts such as GolemCavernLava) keep
-- rewriting Ambient / OutdoorAmbient / Brightness every frame, so a one-shot
-- assignment was overwritten immediately.  While Full bright is on the values are
-- re-applied at the very end of the render step, after every other writer.
local FB_BIND = 'MNGOFullBright'
local fbSaved, fbBound = nil, false

-- is the camera inside terrain water? one voxel read, polled at 5 Hz
Gfx.underCache = { at = 0, v = false }
function Gfx.cameraUnderwater()
    local underCache = Gfx.underCache
    local now = os.clock()
    if now - underCache.at < 0.2 then return underCache.v end
    underCache.at = now
    local cam = workspace.CurrentCamera
    local v = underCache.v
    if cam then
        local p = cam.CFrame.Position
        local cx, cy, cz = math.floor(p.X / 4) * 4, math.floor(p.Y / 4) * 4, math.floor(p.Z / 4) * 4
        local ok, mats = pcall(function()
            return workspace.Terrain:ReadVoxels(Region3.new(Vector3.new(cx, cy, cz), Vector3.new(cx + 4, cy + 4, cz + 4)), 4)
        end)
        if ok and mats and mats[1] and mats[1][1] then
            if mats[1][1][1] == Enum.Material.Water then
                v = true
                underCache.dry = 0
            else
                -- leaving the water needs two dry reads in a row, so a wave edge or a failed read does not flicker the effects
                underCache.dry = (underCache.dry or 0) + 1
                if underCache.dry >= 2 then v = false end
            end
        end
    end
    underCache.v = v
    return v
end
F.cameraUnderwater = Gfx.cameraUnderwater

-- under water the bloom and sun-ray effects blow out against full-bright ambient and shimmer; they are switched off while
-- the camera is in water and put back when it leaves (or full bright is turned off)
Gfx.fbMuted = {}
function Gfx.fbRestoreEffects()
    local fbMuted = Gfx.fbMuted
    if Gfx.fbFog then
        local f = Gfx.fbFog
        Gfx.fbFog = nil
        if not C.GfxNoFog then pcall(function() Lighting.FogEnd, Lighting.FogStart = f.fe, f.fs end) end
    end
    for eff, was in pairs(fbMuted) do
        if eff.Parent then pcall(function() eff.Enabled = was end) end
    end
    table.clear(fbMuted)
end

local function fullBrightStep()
    local white = Color3.new(1, 1, 1)
    local fbMuted = Gfx.fbMuted
    if Gfx.cameraUnderwater() then
        for _, cls in ipairs({ 'BloomEffect', 'SunRaysEffect' }) do
            for _, eff in ipairs(Lighting:GetChildren()) do
                if eff:IsA(cls) and eff.Enabled then fbMuted[eff] = true; eff.Enabled = false end
            end
        end
        if Lighting.FogEnd < 1e8 then
            Gfx.fbFog = Gfx.fbFog or { fe = Lighting.FogEnd, fs = Lighting.FogStart }
            Lighting.FogEnd = 1e9; Lighting.FogStart = 1e9
        end
    elseif next(fbMuted) ~= nil or Gfx.fbFog then
        Gfx.fbRestoreEffects()
    end
    if Lighting.Ambient ~= white then Lighting.Ambient = white end
    if Lighting.OutdoorAmbient ~= white then Lighting.OutdoorAmbient = white end
    if Lighting.Brightness ~= 3 then Lighting.Brightness = 3 end
    local atm = Lighting:FindFirstChildOfClass('Atmosphere')
    if atm then
        if atm.Density ~= 0 then atm.Density = 0 end
        if atm.Haze ~= 0 then atm.Haze = 0 end
    end
end

local function setFullBright(on)
    if on then
        if not fbSaved then
            local atm = Lighting:FindFirstChildOfClass('Atmosphere')
            fbSaved = {
                ambient = Lighting.Ambient, outdoor = Lighting.OutdoorAmbient,
                brightness = Lighting.Brightness,
                atm = atm, density = atm and atm.Density, haze = atm and atm.Haze,
            }
        end
        if not fbBound then
            fbBound = true
            pcall(function() RunService:UnbindFromRenderStep(FB_BIND) end)
            RunService:BindToRenderStep(FB_BIND, Enum.RenderPriority.Last.Value, function()
                if not running then return end
                local ok, err = pcall(fullBrightStep)
                if not ok then log('ERROR', 'fullbright: ' .. tostring(err)) end
            end)
        end
    else
        if fbBound then
            fbBound = false
            pcall(function() RunService:UnbindFromRenderStep(FB_BIND) end)
        end
        Gfx.fbRestoreEffects()
        if fbSaved then
            local sv = fbSaved
            fbSaved = nil
            pcall(function()
                Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness = sv.ambient, sv.outdoor, sv.brightness
                if sv.atm and sv.atm.Parent then sv.atm.Density, sv.atm.Haze = sv.density, sv.haze end
            end)
        end
    end
end

-- clear water: terrain water fully transparent, no reflections, no waves. written every frame at the end of the render step
-- because the ocean depth look and scuba vision scripts also write WaterTransparency
Gfx.cw = { bind = 'MNGOClearWater', saved = nil, bound = false }
function Gfx.clearWaterStep()
    local t = workspace.Terrain
    if t.WaterTransparency ~= 1 then t.WaterTransparency = 1 end
    if t.WaterReflectance ~= 0 then t.WaterReflectance = 0 end
    if t.WaterWaveSize ~= 0 then t.WaterWaveSize = 0 end
end
function Gfx.setClearWater(on)
    local cw = Gfx.cw
    local t = workspace:FindFirstChildOfClass('Terrain')
    if not t then return end
    if on then
        if not cw.saved then
            cw.saved = { trans = t.WaterTransparency, refl = t.WaterReflectance, wave = t.WaterWaveSize }
        end
        if not cw.bound then
            cw.bound = true
            pcall(function() RunService:UnbindFromRenderStep(cw.bind) end)
            RunService:BindToRenderStep(cw.bind, Enum.RenderPriority.Last.Value, function()
                if not running then return end
                local ok, err = pcall(Gfx.clearWaterStep)
                if not ok then log('ERROR', 'clear water: ' .. tostring(err)) end
            end)
        end
    else
        if cw.bound then
            cw.bound = false
            pcall(function() RunService:UnbindFromRenderStep(cw.bind) end)
        end
        if cw.saved then
            local sv = cw.saved
            cw.saved = nil
            pcall(function() t.WaterTransparency, t.WaterReflectance, t.WaterWaveSize = sv.trans, sv.refl, sv.wave end)
        end
    end
end

local function gfxApplyLighting()
    local saved = Gfx.lighting
    local function cache(k, getter)
        if saved[k] == nil then saved[k] = getter() end
    end
    -- Fog
    if C.GfxNoFog then
        cache('fogEnd',   function() return Lighting.FogEnd end)
        cache('fogStart', function() return Lighting.FogStart end)
        Lighting.FogEnd   = 1e9
        Lighting.FogStart = 1e9
    elseif saved.fogEnd ~= nil then
        pcall(function()
            Lighting.FogEnd   = saved.fogEnd
            Lighting.FogStart = saved.fogStart
        end)
        saved.fogEnd, saved.fogStart = nil, nil
    end
    -- Shadows
    if C.GfxNoShadows then
        cache('shadows', function() return Lighting.GlobalShadows end)
        Lighting.GlobalShadows = false
    elseif saved.shadows ~= nil then
        pcall(function() Lighting.GlobalShadows = saved.shadows end)
        saved.shadows = nil
    end
    -- Full bright (enforced every frame, see setFullBright)
    setFullBright(C.GfxFullBright)
    Gfx.setClearWater(C.GfxClearWater)
    -- Terrain water
    local terrain = workspace:FindFirstChildOfClass('Terrain')
    if terrain then
        if C.GfxHideWater then
            if Gfx.terrainWater == nil then
                Gfx.terrainWater = {
                    trans = terrain.WaterTransparency,
                    refl  = terrain.WaterReflectance,
                    wave  = terrain.WaterWaveSize,
                }
            end
            pcall(function()
                terrain.WaterTransparency = 1
                terrain.WaterReflectance  = 0
                terrain.WaterWaveSize     = 0
            end)
        elseif Gfx.terrainWater then
            pcall(function()
                terrain.WaterTransparency = Gfx.terrainWater.trans
                terrain.WaterReflectance  = Gfx.terrainWater.refl
                terrain.WaterWaveSize     = Gfx.terrainWater.wave
            end)
            Gfx.terrainWater = nil
        end
    end
end

gfxRefresh = function()
    gfxSweep()           -- first toggle triggers the classification pass
    gfxReapplyAll()
    gfxApplyLighting()
    -- hook descendants added so new foliage obeys the toggles
    if not Gfx.hookedAdded then
        Gfx.hookedAdded = true
        connect(workspace.DescendantAdded, function(inst)
            local cat = classifyGfx(inst)
            if cat then
                Gfx.classified[inst] = cat
                applyGfxToPart(inst, cat)
            end
        end)
    end
end

gfxRestoreAll = function()
    -- flip every toggle off and reapply to restore
    C.GfxHideGrass  = false; C.GfxHideLeaves = false
    C.GfxHideTrees  = false; C.GfxHideRocks  = false
    C.GfxHideWater  = false; C.GfxNoFog      = false
    C.GfxNoShadows  = false; C.GfxFullBright = false; C.GfxClearWater = false
    gfxReapplyAll()
    gfxApplyLighting()
end

--==================================================================
--  AIM
--  Target part, priority, FOV cone, smoothing, activation and own-tribe /
--  line-of-sight filters all live in C.Aim*. bestTarget() is the single
--  selector used by the render loop, the Lock bind, click aim and the hook.
--==================================================================
-- Creature head point as a fraction of the Hitbox size, in Hitbox local space.
-- [unverified | live-probed 2026-12-17] creatures have no Humanoid; their
-- PrimaryPart is a transparent CanQuery box named 'Hitbox' (the Region*/Fixed
-- rig parts are species-specific and offset from it, so they are not used).
-- Front is ASSUMED to be -Z (LookVector); confirm on a moving creature.
local CreatureHeadFrac  = Vector3.new(0, 0.30, -0.35)
local CreatureChestFrac = Vector3.new(0, 0.12, -0.10)
local CreatureRootFrac  = Vector3.new(0, -0.25, 0)
-- approximations on the creature's hitbox box (front is -Z): lower body, bottom edge, front paws
local CreatureLegsFrac  = Vector3.new(0, -0.38, -0.05)
local CreatureFeetFrac  = Vector3.new(0, -0.48, -0.10)
local CreatureHandsFrac = Vector3.new(0, -0.40, -0.38)

local function hitboxOf(vis)
    if vis:IsA('BasePart') then return vis end
    if vis:IsA('Model') then
        return vis.PrimaryPart or vis:FindFirstChild('Hitbox') or vis:FindFirstChildWhichIsA('BasePart', true)
    end
end

local function firstPart(vis, names)
    for _, n in ipairs(names) do
        local p = vis:FindFirstChild(n)
        if p and p:IsA('BasePart') then return p end
    end
end

local function crosshairDot(camera, point)
    local delta = point - camera.CFrame.Position
    local m = delta.Magnitude
    if m < 0.5 then return -1 end
    return camera.CFrame.LookVector:Dot(delta / m)
end

-- the limb (of a left / right pair) closest to the crosshair
local function limbPart(vis, camera, names)
    local best, bestDot
    for _, n in ipairs(names) do
        local p = vis:FindFirstChild(n)
        if p and p:IsA('BasePart') then
            local dot = crosshairDot(camera, p.Position)
            if not bestDot or dot > bestDot then best, bestDot = p, dot end
        end
    end
    return best
end

-- returns the aim point and the part used to measure the target's motion
local function aimSample(o, d, camera)
    local vis = (d and d.visual) or o
    if not vis or not vis.Parent then return end
    local choice = C.AimPart
    if d.kind == 'creature' then
        local hb = hitboxOf(vis)
        if not hb then return end
        local cf, sz = hb.CFrame, hb.Size
        local function at(f)
            return cf:PointToWorldSpace(Vector3.new(sz.X * f.X, sz.Y * f.Y, sz.Z * f.Z))
        end
        if choice == 'Head'  then return at(CreatureHeadFrac),  hb end
        if choice == 'Chest' then return at(CreatureChestFrac), hb end
        if choice == 'Root'  then return at(CreatureRootFrac),  hb end
        if choice == 'Legs'  then return at(CreatureLegsFrac),  hb end
        if choice == 'Feet / boots' then return at(CreatureFeetFrac), hb end
        if choice == 'Hands' then return at(CreatureHandsFrac), hb end
        if choice == 'Closest to crosshair' then
            local best, bestDot
            for _, f in ipairs({ CreatureHeadFrac, CreatureChestFrac, CreatureRootFrac }) do
                local p = at(f)
                local dot = crosshairDot(camera, p)
                if not bestDot or dot > bestDot then best, bestDot = p, dot end
            end
            return best, hb
        end
        return cf.Position, hb
    end
    if vis:IsA('BasePart') then return vis.Position, vis end
    local part
    if choice == 'Head' then
        part = firstPart(vis, { 'Head' })
    elseif choice == 'Chest' then
        part = firstPart(vis, { 'UpperTorso', 'Torso' })
    elseif choice == 'Root' then
        part = firstPart(vis, { 'HumanoidRootPart', 'LowerTorso' })
    elseif choice == 'Legs' then
        part = limbPart(vis, camera, { 'LeftUpperLeg', 'RightUpperLeg', 'LeftLowerLeg', 'RightLowerLeg', 'Left Leg', 'Right Leg' })
    elseif choice == 'Feet / boots' then
        part = limbPart(vis, camera, { 'LeftFoot', 'RightFoot', 'Left Leg', 'Right Leg' })
    elseif choice == 'Hands' then
        part = limbPart(vis, camera, { 'LeftHand', 'RightHand', 'Left Arm', 'Right Arm' })
    elseif choice == 'Body center' then
        local root = firstPart(vis, { 'HumanoidRootPart', 'UpperTorso', 'Torso' })
        if vis:IsA('Model') then
            local ok, cf = pcall(function() return (vis:GetBoundingBox()) end)
            if ok and cf then return cf.Position, root or hitboxOf(vis) end
        end
        part = root
    elseif choice == 'Closest to crosshair' then
        local bestDot, n = -2, 0
        for _, p in ipairs(vis:GetDescendants()) do
            if p:IsA('BasePart') and p.Transparency < 1 then
                n += 1
                if n > 40 then break end
                local dot = crosshairDot(camera, p.Position)
                if dot > bestDot then bestDot, part = dot, p end
            end
        end
    end
    -- fall back down the body if the chosen part is missing (streamed out, odd rig)
    part = part or firstPart(vis, { 'Head', 'UpperTorso', 'Torso', 'HumanoidRootPart' })
        or vis:FindFirstChildWhichIsA('BasePart', true)
    if not part then return end
    return part.Position, part
end

-- measured velocity for targets that are moved by CFrame (AssemblyLinearVelocity stays 0)
local function targetVelocity(d, part)
    local now = os.clock()
    local pos = part.Position
    if not d.pPos then
        d.pPos, d.pT, d.vel = pos, now, Vector3.zero
    else
        local dt = now - d.pT
        if dt >= 0.05 then
            d.vel = dt < 0.6 and (pos - d.pPos) / dt or Vector3.zero
            d.pPos, d.pT = pos, now
        end
    end
    local pv = part.AssemblyLinearVelocity
    if pv.Magnitude > d.vel.Magnitude then return pv end
    return d.vel
end

local function predictedPoint(d, point, motionPart)
    if not C.AimPrediction or not motionPart then return point end
    local v = targetVelocity(d, motionPart)
    if v.Magnitude < 1 then return point end
    local lead = v * (C.AimLeadMs / 1000)
    if lead.Magnitude > 40 then lead = lead.Unit * 40 end   -- don't over-lead teleporting targets
    return point + lead
end

local function isFriendly(o, d)
    if d.kind == 'creature' then return d.class == 'own' end
    local p = d.player
    if p then
        local tid = p:GetAttribute('BW_TribeId')
        if typeof(tid) == 'number' and localIdentity.tribeId ~= nil and tid == localIdentity.tribeId then
            return true
        end
    end
    return isOwnOrTribal(o, d) or isAlly(o, d)
end

local function targetAllowed(o, d)
    if d.kind == 'creature' then
        if not C.AimCreatures then return false end
        if d.class == 'wild' then
            if not C.AimWild then return false end
        elseif not C.AimTamed then
            return false
        end
        if typeof(d.level) == 'number' and d.level < C.AimMinLevel then return false end
        if typeof(d.hp) == 'number' and d.hp <= 0 then return false end   -- corpses are not targets
        if C.AimSleepersOnly and not isSleeper(o) then return false end
    elseif d.kind == 'player' or d.kind == 'npc' then
        if not C.AimPlayers then return false end
        local h = d.hum
        if h == nil then h = o:FindFirstChildOfClass('Humanoid') or false; d.hum = h end
        if h and h.Health <= 0 then return false end
    else
        return false
    end
    if C.AimSkipOwnTribe and isFriendly(o, d) then return false end
    return true
end

local function visibleTarget(camera, o, visual, pos)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = { o }
    if visual and visual ~= o then table.insert(exclude, visual) end
    if player.Character then table.insert(exclude, player.Character) end
    params.FilterDescendantsInstances = exclude
    return workspace:Raycast(camera.CFrame.Position, pos - camera.CFrame.Position, params) == nil
end

-- when the chosen part is behind cover, another part of the same player that is in the open is used instead
F.altParts = { { 'UpperTorso', 'Torso' }, { 'Head' }, { 'HumanoidRootPart', 'LowerTorso' } }
function F.visiblePoint(camera, o, d, point)
    if visibleTarget(camera, o, d.visual, point) then return point end
    if d.kind == 'player' or d.kind == 'npc' then
        local vis = d.visual or o
        for _, names in ipairs(F.altParts) do
            local part = firstPart(vis, names)
            if part then
                local p = predictedPoint(d, part.Position, part)
                if visibleTarget(camera, o, d.visual, p) then return p end
            end
        end
    end
    return nil
end

-- Target choice (the expensive part: every tracked entry is sampled, scored and
-- optionally ray-checked) runs at 20 Hz.  The aim point of the chosen target is
-- re-sampled on every call, so Lock / Silent still follow it smoothly.
local SELECT_INTERVAL = 0.05
local aimCache = { selAt = -1, pointAt = -1, target = nil, point = nil }

-- fovDeg / maxDist default to the aimbot's; passive = do not touch the aimbot's stickiness memory (triggerbot)
local function scanTargets(camera, now, fovDeg, maxDist, passive)
    fovDeg  = fovDeg  or C.AimFov
    maxDist = maxDist or C.AimMaxDistance
    local origin   = camera.CFrame.Position
    local look     = camera.CFrame.LookVector
    local fovLimit = math.cos(math.rad(math.clamp(fovDeg, 0.5, 89)))
    local best, bestScore, bestPoint
    -- cheap pivot pre-filter (distance and a widened cone) before any per-part sampling
    local fovWide = math.cos(math.rad(math.min(89, fovDeg + 25)))
    local maxPre  = maxDist + 40
    for o, d in pairs(tracked) do
        local k = d.kind
        local near = false
        if o ~= demoTarget and (k == 'creature' or k == 'player' or k == 'npc') then
            local delta0 = o:GetPivot().Position - origin
            local m0 = delta0.Magnitude
            near = m0 <= maxPre and (m0 < 15 or look:Dot(delta0 / m0) >= fovWide)
        end
        if near and targetAllowed(o, d) then
            local point, motion = aimSample(o, d, camera)
            if point then
                point = predictedPoint(d, point, motion)
                local delta = point - origin
                local dist  = delta.Magnitude
                if dist <= maxDist and dist > 1 then
                    local dot = look:Dot(delta / dist)
                    if dot >= fovLimit then
                        local score
                        if C.AimPriority == 'Closest to crosshair' then
                            score = (1 - dot) * 1000
                        elseif C.AimPriority == 'Closest distance' then
                            score = dist
                        elseif C.AimPriority == 'Lowest health' then
                            local ratio = (typeof(d.hp) == 'number' and typeof(d.maxhp) == 'number' and d.maxhp > 0)
                                and math.clamp(d.hp / d.maxhp, 0, 1) or 1
                            score = ratio * 1000 + (1 - dot) * 100
                        else -- Balanced: the V48 formula
                            score = (1 - dot) * 2000 + dist * 0.4
                        end
                        if not passive and o == lastAimTarget and now - lastAimTick < C.AimStickiness then
                            score = score * 0.5
                        end
                        if not bestScore or score < bestScore then
                            local usePoint = point
                            if C.AimVisibleOnly then usePoint = F.visiblePoint(camera, o, d, point) end
                            if usePoint then best, bestScore, bestPoint = o, score, usePoint end
                        end
                    end
                end
            end
        end
    end
    if best and not passive then lastAimTarget, lastAimTick = best, now end
    return best, bestPoint
end

local function bestTarget()
    local now = os.clock()
    if now - aimCache.pointAt < 0.004 then return aimCache.target, aimCache.point end
    local camera = workspace.CurrentCamera
    if not camera then return end
    local t = aimCache.target
    local d = t and tracked[t]
    local point
    if not d or not t.Parent or now - aimCache.selAt >= SELECT_INTERVAL then
        aimCache.selAt = now
        t, point = scanTargets(camera, now)
    else
        local sample, motion = aimSample(t, d, camera)
        if sample then point = predictedPoint(d, sample, motion) end
        if not point then t = nil end
    end
    aimCache.pointAt, aimCache.target, aimCache.point = now, t, point
    return t, point
end

-- TRIGGERBOT: its own cone, range and delay; clicks through the executor's mouse functions
do
    local mPress, mRelease
    pcall(function() mPress = mouse1press; mRelease = mouse1release end)
    local firstSeen, pressed, pressAt, nextAt = nil, false, 0, 0
    local function release()
        if pressed then pcall(mRelease); pressed = false end
    end
    local function menuOpen()
        if Library.Toggled then return true end
        local open = false
        pcall(function() open = InventoryUI and InventoryUI.isOpen and InventoryUI.isOpen() end)
        return open
    end
    connect(RunService.Heartbeat, function()
        if not running then return end
        local focused = true
        pcall(function() focused = isrbxactive() end)   -- never click while Roblox is in the background
        local active = C.TriggerBot and mPress and focused and not C.Freecam and not isTyping() and not menuOpen()
        local camera = workspace.CurrentCamera
        if not active or not camera then
            firstSeen = nil
            release()
            return
        end
        local now = os.clock()
        local target = scanTargets(camera, now, C.TriggerFov, C.TriggerRange, true)
        if not target then
            firstSeen = nil
            release()
            return
        end
        firstSeen = firstSeen or now
        D.triggerTarget = target.Name
        if now - firstSeen < C.TriggerDelay / 1000 then return end
        if pressed then
            if now - pressAt >= 0.045 then release() end
        elseif now >= nextAt then
            pcall(mPress)
            pressed, pressAt = true, now
            nextAt = now + C.TriggerInterval / 1000
            D.triggerClicks = (D.triggerClicks or 0) + 1
        end
    end)
    F.triggerRelease = release
end

local restoreToken = 0
local function snapTo(point)
    local camera = workspace.CurrentCamera
    if not camera then return end
    local saved = camera.CFrame
    restoreToken += 1
    local token = restoreToken
    camera.CFrame = CFrame.lookAt(saved.Position, point)
    local char = player.Character
    local root = char and char:FindFirstChild('HumanoidRootPart')
    if root then
        root.CFrame = CFrame.lookAt(root.CFrame.Position,
            Vector3.new(point.X, root.CFrame.Position.Y, point.Z))
    end
    task.delay(0.05, function()
        if token ~= restoreToken then return end
        if camera and camera.Parent then camera.CFrame = saved end
    end)
end

local function silentYaw(point)
    local char = player.Character
    local root = char and char:FindFirstChild('HumanoidRootPart')
    if not root then return end
    root.CFrame = CFrame.lookAt(root.CFrame.Position,
        Vector3.new(point.X, root.CFrame.Position.Y, point.Z))
end

-- Lock mode: frame-rate independent exponential smoothing toward the target.
-- AimSmooth 0 -> alpha 1 (instant); 95 -> very slow glide.
local function smoothAlpha(dt)
    local s = math.clamp(C.AimSmooth, 0, 95) / 100
    if s <= 0 then return 1 end
    return 1 - s ^ (math.clamp(dt, 0, 0.1) * 60)
end

local function lockActive()
    local a = C.AimActivation
    if a == 'Holding fire (LMB)' then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
    if a == 'Holding aim (RMB)'  then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) end
    return true
end

local function lockOnto(point, dt)
    local camera = workspace.CurrentCamera
    if not camera then return end
    local alpha = smoothAlpha(dt)
    local camCF = camera.CFrame
    camera.CFrame = camCF:Lerp(CFrame.lookAt(camCF.Position, point), alpha)
    if C.AimTurnBody then
        local char = player.Character
        local root = char and char:FindFirstChild('HumanoidRootPart')
        if root then
            local rcf = root.CFrame
            root.CFrame = rcf:Lerp(
                CFrame.lookAt(rcf.Position, Vector3.new(point.X, rcf.Position.Y, point.Z)), alpha)
        end
    end
end

local function fireAim()
    if C.Freecam then return end
    local _, p = bestTarget()
    if not p then return end
    if C.AimMode == 'Silent' then
        -- the hook redirects the shot itself; only fall back to turning the body when it is unavailable
        if not D.hookInstalled then silentYaw(p) end
    elseif C.AimMode == 'Snap' then snapTo(p) end
end

-- the game's own camera is bound at Camera + 1 (BW_Camera); the lock runs after it so it is not overwritten
local AIM_BIND = 'MNGOAimLock'
pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
RunService:BindToRenderStep(AIM_BIND, Enum.RenderPriority.Camera.Value + 2, function(dt)
    if not running or not C.Aim or C.AimMode ~= 'Lock' or C.Freecam then return end
    if isTyping() or not lockActive() then return end
    protect('aim-lock', function()
        local _, p = bestTarget()
        if p then lockOnto(p, dt) end
    end)
end)

--==================================================================
--  SILENT AIM HOOK (raycast and camera-ray redirect)
--  Gated on: C.Aim && C.AimMode == 'Silent', MB1 held, raycast starts near camera
--  and points roughly along camera look. Everything else passes through
--  so physics queries, UI picking and interaction probes stay intact.
--==================================================================
-- Inside the __namecall hook every `obj:Method()` call re-enters the hook and
-- overwrites the stored namecall method, so the original Raycast / ScreenPointToRay
-- would then run under the wrong name ("IsMouseButtonPressed is not a valid member
-- of Workspace").  Helpers used by the hook therefore call plain function
-- references, and the hook restores the method name before calling the original.
local uisMouseDown = UIS.IsMouseButtonPressed
local function isShooting()
    if D.dbgForce then return true end   -- live-test switch, never set by the script itself
    return uisMouseDown(UIS, Enum.UserInputType.MouseButton1)
end

-- bestTarget may raycast (visible-only); keep that from re-entering the hook
local inHook = false
local function hookTarget()
    inHook = true
    local ok, t, p = pcall(bestTarget)
    inHook = false
    if ok then return t, p end
end

local function tryRedirect(self, method, args)
    if not running then return false end
    if not (C.Aim and C.AimMode == 'Silent') or C.Freecam then return false end
    if inHook then return false end
    if exCheckCall and not D.dbgForce and exCheckCall() then return false end
    D.hookGameCalls += 1   -- aim query from a game thread (ClimbGuard, InteractController, ...)
    if not isShooting() then return false end

    local camera = workspace.CurrentCamera
    if not camera then return false end
    local camPos  = camera.CFrame.Position
    local camLook = camera.CFrame.LookVector

    if self == workspace and method == 'Raycast' then
        local origin    = args[1]
        local direction = args[2]
        if typeof(origin)    ~= 'Vector3' then return false end
        if typeof(direction) ~= 'Vector3' then return false end
        local dirMag = direction.Magnitude
        if dirMag < 1 then return false end
        -- only redirect raycasts that look like weapon traces:
        -- origin near the camera and direction aligned with look
        -- the game starts third-person casts on the camera look axis ahead of the camera
        -- (AimMath.rayStart) and re-starts them further along it after skipping cage bars /
        -- shot volumes (ArrowStick.raycast), so accept any origin close to the look axis
        local toO = origin - camPos
        local along = toO:Dot(camLook)
        if along < -1 or along > 80 then return false end
        if (toO - camLook * along).Magnitude > 4 then return false end
        if camLook:Dot(direction / dirMag) < 0.5 then return false end
        local _, point = hookTarget()
        if not point then return false end
        args[2] = (point - origin).Unit * dirMag
        return true
    end

    if (method == 'ScreenPointToRay' or method == 'ViewportPointToRay')
       and typeof(self) == 'Instance' and self.ClassName == 'Camera' then
        local _, point = hookTarget()
        if not point then return false end
        -- caller expects a Ray back; we build one straight to the target
        local dir = point - camPos
        if dir.Magnitude < 1 then return false end
        return true, Ray.new(camPos, dir.Unit * 5000)
    end

    return false
end

-- One shared __namecall layer for the whole executor session.  Re-running the script
-- used to stack another layer per run, and every layer packed the arguments of
-- every namecall in the game.  Now the layer exits immediately unless the call is
-- one of the three aim methods, and a re-run only swaps the handler.
local function installHook()
    if not canHook then return end
    local HOOK_VERSION = 2   -- 2: restores the namecall method after the handler's own namecalls
    local shared = genv.MNGO_HOOK
    if type(shared) == 'table' and shared.old then
        if shared.version == HOOK_VERSION then
            shared.handler = tryRedirect
            D.hookInstalled = true
            log('INFO', 'silent-aim hook layer reused')
            return
        end
        -- a layer from an older build cannot be removed; with no handler it only passes calls through
        shared.handler = nil
    end
    local state = { handler = tryRedirect, version = HOOK_VERSION }
    local ok, err = pcall(function()
        state.old = exHookMM(game, '__namecall', function(self, ...)
            local method = exGetNM()
            if method == 'Raycast' or method == 'ScreenPointToRay' or method == 'ViewportPointToRay' then
                local handler = state.handler
                if handler then
                    local args = table.pack(...)
                    local okr, redirected, replacement = pcall(handler, self, method, args)
                    -- the handler made namecalls of its own: put the real method name back
                    if exSetNM then exSetNM(method) end
                    if okr and redirected then
                        if replacement ~= nil then return replacement end
                        return state.old(self, table.unpack(args, 1, args.n))
                    end
                end
            end
            return state.old(self, ...)
        end)
    end)
    if ok then
        genv.MNGO_HOOK = state
        D.hookInstalled = true
        log('INFO', 'silent-aim __namecall hook installed')
    else
        log('ERROR', 'hook install failed: '..tostring(err))
    end
end
installHook()

--==================================================================
--  LIVE INSERTS, SCANS, POLLS
--==================================================================
local pending = {}
connect(workspace.DescendantAdded, function(o) pending[o] = true end)

if Net then
    protect('slot-listener-attach', function()
        local ev = Net.serverEvent('ContainerCountSync')
        local c = ev.OnClientEvent:Connect(function(p)
            if type(p) == 'table' and type(p.id) == 'number'
               and type(p.used) == 'number' and type(p.slots) == 'number' then
                local mem = contMem[p.id] or {}
                mem.used, mem.slots, mem.countAt = p.used, p.slots, os.clock()
                contMem[p.id] = mem
                local so = idIndex[p.id]
                local sid = so and so:GetAttribute('StructId')
                if typeof(sid) == 'string' and p.slots > 0 then capByStruct[sid] = p.slots end
                local st = slotState[p.id]
                if st then st.ok = true; st.cool = nil; st.fails = 0; st.sentAt = nil end
                local t
                if Interact then
                    local ok, res = pcall(function() return Interact.getTarget() end)
                    if ok then t = res end
                end
                if t and t.id == p.id then D.slotNetAim += 1 else D.slotNetOther += 1 end
            end
        end)
        table.insert(connections, c)
    end)
end

-- Live inserts arrive through DescendantAdded (pending).  The periodic sweeps only
-- catch objects whose attributes were set after they were parented: a cheap pass
-- over the game folders every ScanInterval and a full workspace pass every 20 s
-- (it used to re-walk the whole workspace continuously).
local FocusFolders = { 'BadWaveCreatures', 'BadWaveContainers', 'BadWaveStructures', 'BadWaveSleepers' }
local FULL_SWEEP_EVERY = 20
local lastFullSweep = -1e9

task.spawn(function()
    while running do
        protect('refresh', function()
            refreshSummaries(); refreshOwnerNames(); refreshLocalIdentity()
        end)
        D.containerRoot = containerRoot() ~= nil
        local now = os.clock()
        local list
        if now - lastFullSweep >= FULL_SWEEP_EVERY then
            lastFullSweep = now
            list = workspace:GetDescendants()
        else
            list = {}
            for _, name in ipairs(FocusFolders) do
                local f = workspace:FindFirstChild(name)
                if f then
                    for _, c in ipairs(f:GetChildren()) do
                        table.insert(list, c)
                        if name == 'BadWaveSleepers' then
                            for _, dsc in ipairs(c:GetChildren()) do table.insert(list, dsc) end
                        end
                    end
                end
            end
        end
        local i = 1
        while running and i <= #list do
            local last = math.min(i + 199, #list)
            for j = i, last do protect('sweep', inspect, list[j]) end
            i = last + 1
            RunService.Heartbeat:Wait()
        end
        D.scans += 1
        local n = 0
        for o in pairs(tracked) do if o ~= demoTarget then n += 1 end end
        D.registered = n
        task.wait(math.max(0.5, C.ScanInterval))
    end
end)

task.spawn(function()
    while running do
        protect('slot-poll', pollSlots); task.wait(0.15)
    end
end)

task.spawn(function()
    while running do
        protect('capture', captureOpenContainer); task.wait(0.25)
    end
end)

task.spawn(function()
    while running do
        local budget = 0
        for o in pairs(pending) do
            pending[o] = nil
            protect('live-hook', inspect, o)
            budget += 1
            if budget >= 200 then break end
        end
        RunService.Heartbeat:Wait()
    end
end)

--==================================================================
--  RENDER
--==================================================================
local function bounds(o)
    if not o or not o:IsDescendantOf(workspace) then return end
    if o:IsA('BasePart') then return o.CFrame, o.Size end
    if o:IsA('Model') then
        local pp = o.PrimaryPart
        if pp and pp.Parent then return pp.CFrame, pp.Size end
        if o:FindFirstChildWhichIsA('BasePart', true) then
            return o:GetBoundingBox()
        end
    end
end

local function project(camera, cf, size)
    local low  = Vector2.new( math.huge,  math.huge)
    local high = Vector2.new(-math.huge, -math.huge)
    for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
        local p = camera:WorldToViewportPoint(
            cf:PointToWorldSpace(Vector3.new(size.X * x / 2, size.Y * y / 2, size.Z * z / 2))
        )
        if p.Z <= 0.1 then return end
        low  = Vector2.new(math.min(low.X,  p.X), math.min(low.Y,  p.Y))
        high = Vector2.new(math.max(high.X, p.X), math.max(high.Y, p.Y))
    end end end
    local v = camera.ViewportSize
    if high.X < 0 or high.Y < 0 or low.X > v.X or low.Y > v.Y then return end
    return low, high
end

local function updateDemo(camera)
    if not demoRequested then
        if demoTarget then remove(demoTarget); demoTarget:Destroy(); demoTarget = nil end
        return
    end
    if not demoTarget or not demoTarget.Parent then
        if demoTarget then remove(demoTarget) end
        demoTarget = new('Part', workspace, {
            Name = 'LocalRenderTestFixture', Anchored = true,
            CanCollide = false, CanTouch = false, CanQuery = false,
            Transparency = 1, Size = Vector3.new(2, 3, 2),
        })
        register(demoTarget, 'turret', '[TEST] Sample turret', 'HeavyTurrets')
    end
    demoTarget.CFrame = camera.CFrame * CFrame.new(-6, -3, -22)
end

-- why a tracked entry is hidden by the ESP type toggles (nil = allowed)
local function espBlockReason(d)
    local k = d.kind
    if k == 'player' then
        if not C.Players then return 'players off' end
    elseif k == 'npc' then
        if not C.NPCs then return 'npcs off' end
    elseif k == 'creature' then
        if not C.Creatures then return 'creatures off' end
        if d.class == 'own' then
            if not C.ShowTamed then return 'own tames off' end
        elseif d.class == 'enemy' then
            if not C.ShowEnemyTames then return 'enemy tames off' end
        elseif not C.ShowWild then
            return 'wild off'
        end
        if typeof(d.level) == 'number' and d.level < C.MinCreatureLevel then return 'under level floor' end
    elseif k == 'container' then
        if not C.Containers then return 'containers off' end
        if C['Show_' .. (d.category or 'Other')] == false then return 'container type off' end
    elseif k == 'turret' then
        if not C.Turrets then return 'turrets off' end
        if C['ShowT_' .. (d.category or 'Other')] == false then return 'turret type off' end
    end
end

local candidates, candPool = {}, {}
local frameId = 0

-- Screen rectangle of an entry.  The exact 8-corner projection is the expensive
-- part (8 WorldToViewportPoint calls), so it is done every frame only for close
-- entries and every FULL_PROJECT_EVERY seconds for the rest; in between the cached
-- corner offsets (relative to the pivot's screen point) are rescaled by depth.
local FULL_PROJECT_EVERY = 0.15
local NEAR_EXACT = 45
local function screenRect(camera, o, d, e, now)
    local sx, sy, sz = e.sx, e.sy, e.sz
    if d.pxAt and e.dist >= NEAR_EXACT and now - d.pxAt < FULL_PROJECT_EVERY and sz > 0.1 and d.pxDepth then
        local k = d.pxDepth / sz
        return Vector2.new(sx + d.pxLx * k, sy + d.pxLy * k), Vector2.new(sx + d.pxHx * k, sy + d.pxHy * k)
    end
    local cf, size = bounds(d.visual)
    if not cf then cf, size = bounds(o) end
    if not cf then d.pxAt = nil; return nil, nil, 'no bounds' end
    local low, high = project(camera, cf, size)
    if not low then d.pxAt = nil; return nil, nil, 'projection' end
    d.pxAt, d.pxDepth = now, sz
    d.pxLx, d.pxLy, d.pxHx, d.pxHy = low.X - sx, low.Y - sy, high.X - sx, high.Y - sy
    return low, high
end
local function reject(reason) D.rejected[reason] = (D.rejected[reason] or 0) + 1 end

-- property writes only when the state actually changes
local function setShown(d, flag, obj, v)
    if d[flag] ~= v then d[flag] = v; obj.Visible = v end
end
local function hideEntry(d)
    if d.sl   then d.sl   = false; d.label.Visible = false end
    if d.sb   then d.sb   = false; d.box.Visible   = false end
    if d.sbar then d.sbar = false; d.bar.Visible   = false end
end

local function buildLines(d, entry)
    local lines = {}
    local shownName = (d.player and C.DisplayNames) and d.player.DisplayName or d.name
    if d.kind == 'creature' and typeof(d.tameName) == 'string' and d.tameName ~= '' then
        shownName = shownName .. ' "' .. d.tameName .. '"'
    end
    local isBox = d.kind == 'turret' or d.kind == 'container'
    if C.Compact then
        local parts = { shownName }
        if d.kind == 'creature' and typeof(d.level) == 'number' then
            parts[1] = shownName..' Lv'..d.level
        end
        if C.Distance then table.insert(parts, string.format('%.0fm', entry.dist)) end
        if isBox and C.Slots and typeof(d.slots) == 'number' then
            local cap = typeof(d.capacity) == 'number' and d.capacity or nil
            local t = d.slots .. '/' .. (cap and tostring(cap) or '?')
            if cap and cap > 0 and d.slots >= cap then t = t .. ' FULL'
            elseif d.slots == 0 then t = t .. ' EMPTY' end
            table.insert(parts, t)
        elseif C.Health and typeof(d.hp) == 'number' and typeof(d.maxhp) == 'number' and d.maxhp > 0 then
            table.insert(parts, string.format('%d%%', math.floor(100 * d.hp / d.maxhp)))
        end
        table.insert(lines, table.concat(parts, ' · '))
        if d.kind == 'creature' then table.insert(lines, classTag(d.class)) end
        return lines
    end

    table.insert(lines, shownName)
    if C.Distance then table.insert(lines, string.format('%.0f studs', entry.dist)) end
    if C.Health and typeof(d.hp) == 'number' and typeof(d.maxhp) == 'number' then
        table.insert(lines, 'HP '..number(d.hp)..' / '..number(d.maxhp))
    end
    if C.Tribe and typeof(d.tribe) == 'string' then
        table.insert(lines, 'tribe: '..d.tribe)
    end
    if d.kind == 'creature' then
        if typeof(d.level)  == 'number' then table.insert(lines, 'Lv '..d.level) end
        if typeof(d.temper) == 'string' then
            table.insert(lines, d.temper..(d.tameable and ' / tameable' or ''))
        end
        if typeof(d.diet)  == 'string' then table.insert(lines, d.diet) end
        if typeof(d.state) == 'string' and d.state ~= '' then
            table.insert(lines, 'state: '..d.state)
        end
        if typeof(d.torpor) == 'number' then
            table.insert(lines, 'torpor '..number(d.torpor))
        end
        if d.class ~= 'wild' and typeof(d.owner) == 'string' and d.owner ~= '' then
            table.insert(lines, 'owner: '..d.owner)
        end
        table.insert(lines, classTag(d.class))
    end
    if isBox then
        if C.Ammo and (d.kind == 'turret' or d.category == 'AmmoBoxes')
           and typeof(d.ammo) == 'number' then
            table.insert(lines, 'ammo '..number(d.ammo)
                ..(typeof(d.ammoCapacity) == 'number' and ' / '..number(d.ammoCapacity) or ''))
        end
        if C.Slots then
            local cap = (typeof(d.capacity) == 'number' and d.capacity > 0) and d.capacity or nil
            if typeof(d.slots) == 'number' then
                local t = 'slots ' .. d.slots .. '/' .. (cap and tostring(cap) or '?')
                if cap and d.slots >= cap then
                    t = t .. '  FULL'
                elseif d.slots == 0 then
                    t = t .. '  EMPTY'
                elseif cap and C.Occupancy then
                    t = t .. string.format('  %.0f%%', 100 * d.slots / cap)
                end
                if typeof(d.slotAge) == 'number' and d.slotAge > 6 then
                    t = t .. '  (' .. fmtAge(d.slotAge) .. ' ago)'
                end
                table.insert(lines, t)
            elseif d.kind == 'container' and not C.HideUnknownSlots then
                table.insert(lines, (cap and ('slots ?/' .. cap .. '  ') or '')
                    .. 'not scanned (get within ' .. C.SlotNear .. ' studs)')
            end
        end
        if C.ShowContents and d.kind == 'container' and type(d.items) == 'table' then
            local age = typeof(d.itemsAge) == 'number' and d.itemsAge > 6 and ('  (' .. fmtAge(d.itemsAge) .. ' ago)') or ''
            if #d.items == 0 then
                table.insert(lines, 'contents: empty' .. age)
            else
                table.insert(lines, 'contents:' .. age)
                local shown = math.min(#d.items, C.ContentLines)
                for i = 1, shown do
                    local it = d.items[i]
                    table.insert(lines, string.format('  %dx %s', it.q, it.name))
                end
                if #d.items > shown then table.insert(lines, '  +' .. (#d.items - shown) .. ' more') end
            end
        end
        if d.category == 'Forges' or d.category == 'Fuel' then
            if typeof(d.stationStatus) == 'string' and d.stationStatus ~= '' then
                local pr = typeof(d.stationProgress) == 'number' and string.format(' %.0f%%', d.stationProgress * 100) or ''
                table.insert(lines, d.stationStatus .. pr)
            end
            if typeof(d.fuelSeconds) == 'number' and d.fuelSeconds > 0 then
                table.insert(lines, string.format('fuel %dm', math.floor(d.fuelSeconds / 60)))
            end
        end
        if typeof(d.enabled) == 'boolean' then
            table.insert(lines, d.enabled and 'online' or 'offline')
        end
        if C.Owner and typeof(d.owner) == 'string' then
            table.insert(lines, 'placed by '..d.owner)
        end
    end
    return lines
end

local function renderFrame()
    local camera = workspace.CurrentCamera
    if not camera then return end
    updateDemo(camera)

    if C.Fly    ~= flyActive    then flyActive    = C.Fly;    protect('fly',    setFly,    flyActive) end
    if C.Noclip ~= noclipActive then noclipActive = C.Noclip; protect('noclip', setNoclip, noclipActive) end
    if C.Phase  ~= phaseActive  then phaseActive  = C.Phase;  protect('phase',  setPhase,  phaseActive) end
    if C.Freecam ~= freecamActive then freecamActive = C.Freecam; protect('freecam', setFreecam, freecamActive) end

    if C.Aim then
        -- an aim error must never take the ESP down with it
        local tA = os.clock()
        local okA, t = pcall(bestTarget)
        D.aimMs = D.aimMs * 0.9 + (os.clock() - tA) * 1000 * 0.1
        if not okA then
            log('ERROR', 'aim: ' .. tostring(t))
            t = nil
        end
        D.aimTarget = t and (tracked[t] and tracked[t].name or tostring(t)) or 'none'
    else
        D.aimTarget = 'off'
    end

    if C.Aim and C.ShowFov then
        -- ring = the FOV cone as a screen circle (vertical camera FOV)
        local half = math.rad(camera.FieldOfView) / 2
        local px = math.clamp(
            2 * math.tan(math.rad(math.clamp(C.AimFov, 1, 89))) * (camera.ViewportSize.Y / 2) / math.tan(half),
            20, 4000
        )
        fovRing.Size = UDim2.fromOffset(px, px)
        fovRing.Visible = true
    else
        fovRing.Visible = false
    end
    if C.TriggerBot and C.ShowTriggerFov then
        local half = math.rad(camera.FieldOfView) / 2
        local px = math.clamp(
            2 * math.tan(math.rad(math.clamp(C.TriggerFov, 0.5, 89))) * (camera.ViewportSize.Y / 2) / math.tan(half),
            6, 4000
        )
        trigRing.Size = UDim2.fromOffset(px, px)
        trigRing.Visible = true
    else
        trigRing.Visible = false
    end

    D.demoDrawn = 0; table.clear(D.rejected)
    frameId += 1
    if not C.Enabled then
        for _, d in pairs(tracked) do hideEntry(d) end
        status.Visible = C.Status
        status.Text = 'MNGO  //  OFF'
        return
    end
    -- anti-overlap: screen rects of container/turret labels already placed
    -- (closest first; a further one is hidden when it collides)
    local placedLabelRects = {}
    local now = os.clock()
    local camPos = camera.CFrame.Position
    local n = 0
    local vp = camera.ViewportSize
    for o, d in pairs(tracked) do
        -- liveness / humanoid checks twice a second instead of every frame
        if now - (d.aliveAt or -1) >= 0.5 then
            d.aliveAt = now
            if not o:IsDescendantOf(workspace) or o == player.Character
                or ((d.kind == 'player' or d.kind == 'npc') and not o:FindFirstChildOfClass('Humanoid')) then
                remove(o); continue
            end
        end
        local isDemo = o == demoTarget
        local blocked = espBlockReason(d)
        if blocked then reject(blocked); continue end
        local pivot = isDemo and demoTarget.CFrame.Position or o:GetPivot().Position
        local distance = (camPos - pivot).Magnitude
        if distance > C.MaxDistance then reject('distance'); continue end
        local sp, isOn = camera:WorldToViewportPoint(pivot)
        if C.OnlyOnScreen and distance > 25 then
            -- cheap cull before any data read or box math (pivot behind the camera or far outside the screen)
            local m = distance < 60 and 600 or 250
            if sp.Z <= 0 or sp.X < -m or sp.Y < -m or sp.X > vp.X + m or sp.Y > vp.Y + m then
                reject('off screen')
                if C.Aim and now - d.last >= 0.5 then read(o, d); d.last = now end  -- aim still needs fresh class / level
                continue
            end
        end
        n += 1
        local e = candPool[n]
        if not e then e = {}; candPool[n] = e end
        e.o, e.d, e.dist, e.isDemo = o, d, distance, isDemo
        e.sx, e.sy, e.sz, e.on, e.pivot = sp.X, sp.Y, sp.Z, isOn, pivot
        candidates[n] = e
    end
    for i = #candidates, n + 1, -1 do candidates[i] = nil end
    table.sort(candidates, function(a, b) return a.dist < b.dist end)
    local limit = math.min(n, C.MaxMarkers)
    local turrets, humanoids, containers, creatures, drawn = 0, 0, 0, 0, 0
    local refreshNear = math.max(C.RefreshInterval, 0.08)
    local refreshFar  = math.max(C.RefreshInterval, 0.4)
    for i = 1, limit do
        local entry = candidates[i]; local o, d, isDemo = entry.o, entry.d, entry.isDemo
        if not isDemo then
            if     d.kind == 'turret'    then turrets   += 1
            elseif d.kind == 'container' then containers+= 1
            elseif d.kind == 'creature'  then creatures += 1
            else                              humanoids += 1 end
        end
        if now - d.last >= (entry.dist < 100 and refreshNear or refreshFar) then read(o, d); d.last = now end
        if d.kind == 'container' or d.kind == 'turret' then
            local hasSlots = typeof(d.slots) == 'number'
            if C.HideEmpty and hasSlots and d.slots == 0 then reject('empty filter'); continue end
            if C.HideFull  and hasSlots and typeof(d.capacity) == 'number' and d.capacity > 0
               and d.slots >= d.capacity then reject('full filter'); continue end
        end
        if d.kind ~= 'creature' then
            if C.HideTribe  and isOwnOrTribal(o, d) then D.teamHidden += 1; reject('team filter'); continue end
            if C.HideAllies and isAlly(o, d)        then D.allyHidden += 1; reject('ally filter'); continue end
        else
            if C.HideTribe and d.class == 'own' then
                D.teamHidden += 1; reject('team filter'); continue
            end
        end
        if C.OnlyOnScreen and not entry.on then reject('off screen'); continue end
        if C.RequireLOS and not C.ThroughWalls and not isDemo
           and not visibleTarget(camera, o, d.visual, entry.pivot) then
            reject('occluded'); continue
        end
        local low, high, why = screenRect(camera, o, d, entry, now)
        if not low then reject(why or 'projection'); continue end
        local w, h = math.max(4, high.X - low.X), math.max(4, high.Y - low.Y)

        d.frame = frameId
        if d.kind == 'creature' then
            d.color = classColor(d.class)
        else
            d.color = colorFor(d.kind, d.category)
        end
        -- text is rebuilt ~8x per second; position and boxes follow every frame
        if now - (d.textAt or -1) >= 0.12 then
            d.textAt = now
            local lines = buildLines(d, entry)
            local txt = table.concat(lines, '\n')
            d.lineCount = #lines
            if d.txt ~= txt then d.txt = txt; d.label.Text = txt end
            local ts = C.TextSize
            if d.ts ~= ts then d.ts = ts; d.label.TextSize = ts end
            local tc = C.TextUsesCategory and d.color or Colors.text
            if d.tc ~= tc then d.tc = tc; d.label.TextColor3 = tc end
            local lw = math.max(140, math.min(360, math.floor(w + 60)))
            local lh = math.max(20, d.lineCount * (C.TextSize + 4))
            if d.lw ~= lw or d.lh ~= lh then
                d.lw, d.lh = lw, lh
                d.label.Size = UDim2.fromOffset(lw, lh)
            end
            local tt = 1 - C.TextOpacity / 100
            if d.tt ~= tt then d.tt = tt; d.label.TextTransparency = tt end
            local st = C.Outline and math.max(0.15, tt) or 1
            if d.st ~= st then d.st = st; d.label.TextStrokeTransparency = st end
        end
        local labelW, labelH = d.lw or 140, d.lh or 20
        local labelX = low.X + w / 2 - labelW / 2
        local labelY = low.Y - 4 - labelH
        local showLabel = true
        if d.kind == 'container' or d.kind == 'turret' then
            for _, r in ipairs(placedLabelRects) do
                if labelX < r.x + r.w and labelX + labelW > r.x
                   and labelY < r.y + r.h and labelY + labelH > r.y then
                    showLabel = false; break
                end
            end
        end
        d.label.Position = UDim2.fromOffset(low.X + w / 2, low.Y - 4)
        setShown(d, 'sl', d.label, showLabel)
        if showLabel and (d.kind == 'container' or d.kind == 'turret') then
            table.insert(placedLabelRects, { x = labelX, y = labelY, w = labelW, h = labelH })
        end
        if isDemo then D.demoDrawn = 1 else drawn += 1 end

        if C.Boxes then
            d.box.Position = UDim2.fromOffset(low.X, low.Y)
            d.box.Size     = UDim2.fromOffset(w, h)
            local wi, hi, bt = math.floor(w + 0.5), math.floor(h + 0.5), C.BoxThickness
            if d.bw ~= wi or d.bh ~= hi or d.bt ~= bt then
                d.bw, d.bh, d.bt = wi, hi, bt
                local length = math.max(bt, math.min(18, math.min(w, h) * 0.3))
                for _, c in ipairs(d.corners) do
                    c.line.Size = c.horizontal
                        and UDim2.fromOffset(length, bt)
                        or  UDim2.fromOffset(bt, length)
                end
            end
            if d.boxColor ~= d.color then
                d.boxColor = d.color
                for _, c in ipairs(d.corners) do c.line.BackgroundColor3 = d.color end
                d.fillBox.BackgroundColor3 = d.color
            end
            local fillSig = C.BoxFill and (1 - C.FillOpacity / 100) or -1
            if d.fillSig ~= fillSig then
                d.fillSig = fillSig
                if C.BoxFill then d.fillBox.BackgroundTransparency = fillSig end
                d.fillBox.Visible = C.BoxFill
            end
            setShown(d, 'sb', d.box, true)
        else
            setShown(d, 'sb', d.box, false)
        end
        if C.HealthBars and typeof(d.hp) == 'number'
           and typeof(d.maxhp) == 'number' and d.maxhp > 0 then
            local ratio = math.clamp(d.hp / d.maxhp, 0, 1)
            d.bar.Position = UDim2.fromOffset(low.X - 7, low.Y)
            d.bar.Size     = UDim2.fromOffset(3, h)
            d.fill.Size    = UDim2.fromScale(1, ratio)
            d.fill.BackgroundColor3 = Colors.barBad:Lerp(Colors.barGood, ratio)
            setShown(d, 'sbar', d.bar, true)
        else
            setShown(d, 'sbar', d.bar, false)
        end
    end
    -- everything that was not drawn this frame gets hidden (only touches entries that were visible)
    for _, d in pairs(tracked) do
        if d.frame ~= frameId then hideEntry(d) end
    end
    local flags = {}
    if C.Fly    then table.insert(flags, 'FLY')   end
    if C.Phase  then table.insert(flags, 'PHASE') end
    if C.Freecam then table.insert(flags, 'FREECAM') end
    if C.Noclip then table.insert(flags, 'NOCLIP') end
    if C.Aim    then
        table.insert(flags, 'AIM ' .. string.upper(C.AimMode))
    end
    status.Visible = C.Status
    status.TextColor3 = Colors.fov
    status.Text = string.format(
        'MNGO  //  tur %d · con %d · crt %d · hum %d · live %d%s',
        turrets, containers, creatures, humanoids, drawn,
        #flags > 0 and ('  //  '..table.concat(flags, ' ')) or ''
    )
    D.containersShown = containers
    D.drawn = drawn; D.frames += 1
end

-- Bound after the game camera (Camera + 1), the aim lock (Camera + 2) and the
-- freecam (Camera + 3), so boxes are projected with the camera the frame is
-- actually rendered with.  A plain RenderStepped connection ran before the aim
-- lock moved the camera: the ESP trailed by a frame.
local ESP_BIND = 'MNGOEsp'
pcall(function() RunService:UnbindFromRenderStep(ESP_BIND) end)
RunService:BindToRenderStep(ESP_BIND, Enum.RenderPriority.Camera.Value + 4, function()
    if not running then return end
    local t0 = os.clock()
    local ok, err = pcall(renderFrame)
    D.renderMs = D.renderMs * 0.9 + (os.clock() - t0) * 1000 * 0.1
    if not ok then
        D.frameErrors += 1
        D.lastError = tostring(err)
        log('ERROR', 'render frame: '..tostring(err))
    end
end)

--==================================================================
--  DIAGNOSTICS PANEL REFRESH
--==================================================================
task.spawn(function()
    while running do
        protect('diag', function()
            if containerStatusLabel then
                local scanned, withItems = 0, 0
                for _, m in pairs(contMem) do
                    if m.used then scanned += 1 end
                    if m.items then withItems += 1 end
                end
                containerStatusLabel:SetText(string.format(
                    'boxes shown %d · counted %d · contents seen %d · requests %d · no reply %d\nserver answers inside ~10 studs only; open a box to record its items',
                    D.containersShown, scanned, withItems, D.slotNetSent, D.slotNetDrop
                ))
            end
            if aimStatusLabel then
                aimStatusLabel:SetText(string.format(
                    '%s  //  mode %s  //  part %s\ntarget: %s\nhook %s',
                    C.Aim and 'ON' or 'OFF', C.AimMode, C.AimPart, D.aimTarget,
                    D.hookInstalled and 'installed' or (canHook and 'off' or 'unsupported')))
            end
            if moveStatusLabel then
                local on = {}
                if C.Fly then table.insert(on, 'fly') end
                if C.Noclip then table.insert(on, 'noclip') end
                if C.Phase then table.insert(on, string.format('phase (%d parts)', D.phased)) end
                if C.Freecam then table.insert(on, 'freecam') end
                moveStatusLabel:SetText(#on > 0 and ('active: ' .. table.concat(on, ', ')) or 'all movement off')
            end
            if diagLabel then
                local parts = {
                    string.format('registered %d  //  drawn %d  //  frames %d  //  errors %d',
                        D.registered, D.drawn, D.frames, D.frameErrors),
                    string.format('net %s  //  BuildDefs %s  //  Registry %s',
                        Net and 'ok' or 'missing',
                        BuildDefs and 'ok' or 'missing',
                        CreatureRegistry and 'ok' or 'missing'),
                    string.format('replies  aim %d / other %d  //  sent %d  //  drops %d',
                        D.slotNetAim, D.slotNetOther, D.slotNetSent, D.slotNetDrop),
                    string.format('hook %s  //  phased %d',
                        D.hookInstalled and 'installed' or (canHook and 'off' or 'unsupported'),
                        D.phased),
                    string.format('aim target: %s  //  esp %.2f ms/frame (aim %.2f)', D.aimTarget, D.renderMs, D.aimMs),
                }
                diagLabel:SetText(table.concat(parts, '\n'))
            end
        end)
        task.wait(0.5)
    end
end)

--==================================================================
--  INPUT ROUTING
--  Menu / fly / noclip / phase / aim / aim-mode / unload keys are library
--  KeyPickers now. Only the MB1 -> aim click (Silent yaw / Snap) stays here.
--==================================================================
connect(UIS.InputBegan, function(input, processed)
    if processed then return end
    if UIS:GetFocusedTextBox() ~= nil then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 and C.Aim and C.AimMode ~= 'Lock' then
        fireAim()
    end
end)

--==================================================================
--  AUTO REJOIN AND RESUME (server restarts, kicks, sent to the lobby)
--  only Roblox services and the game's own remotes. No OS input.
--==================================================================
;(function()
    local GuiService = game:GetService('GuiService')
    local HttpService = game:GetService('HttpService')
    local function notify(msg, secs) pcall(function() Library:Notify(tostring(msg), secs or 4) end) end
    local CoreGui    = game:GetService('CoreGui')
    local TeleportSvc = game:GetService('TeleportService')

    local FOLDER     = 'MNGO/PRIMAL-Evolved'
    local STATE_FILE = FOLDER .. '/resume.json'
    local CMD_FILE   = FOLDER .. '/rejoin_cmd.txt'
    local MAX_AGE    = 7200                       -- seconds since the last save a resume stays valid
    local WANT_KEYS  = { 'RouteOn', 'AutoFarm', 'AutoCraft' }
    local BACKOFF    = { 5, 10, 20, 40, 60, 60, 60, 60 }
    local LOBBY_WAIT = 35                         -- the game's own lobby rejoin gets this long first
    local JOIN_SPACING = 7                        -- JoinWorld is rate limited to 1 per 5 s, burst 2
    local TELEPORT_WAIT = 25
    -- [place 125688046049749 | read live from the lobby client 2026-12-17 | confirmed] the lobby place ("PRIMAL: Evolved (BETA 1.01)")
    local LOBBY_PLACE_ID = 125688046049749

    local confirmedLobby, lobbyPlaceId = LOBBY_PLACE_ID, LOBBY_PLACE_ID
    local lastState = nil
    local busy, pending, queued = false, false, false
    local leaving = false     -- set once a teleport/disconnect starts: the route stops by itself then, which must not overwrite the saved state
    local tpFailed = nil
    local statusLabel

    local function setStatus(text)
        F.rejoinText = text
        if statusLabel then pcall(function() statusLabel:SetText('status: ' .. text) end) end
    end

    ----------------------------------------------------------------
    -- files
    local function ensureFolders()
        pcall(function()
            if type(makefolder) ~= 'function' or type(isfolder) ~= 'function' then return end
            if not isfolder('MNGO') then makefolder('MNGO') end
            if not isfolder(FOLDER) then makefolder(FOLDER) end
        end)
    end
    local function readText(path)
        if type(isfile) ~= 'function' or type(readfile) ~= 'function' then return nil end
        local ok, body = pcall(function() if isfile(path) then return readfile(path) end end)
        if ok and type(body) == 'string' then return body end
        return nil
    end
    local function readJson(path)
        local body = readText(path)
        if not body or body == '' then return nil end
        local ok, t = pcall(HttpService.JSONDecode, HttpService, body)
        if ok and type(t) == 'table' then return t end
        return nil
    end
    local function writeJson(path, t)
        if type(writefile) ~= 'function' then return false end
        ensureFolders()
        return (pcall(function() writefile(path, HttpService:JSONEncode(t)) end))
    end

    ----------------------------------------------------------------
    -- what the world looks like (all read from the running game)
    local function isWorld() return type(workspace:GetAttribute('BW_WorldName')) == 'string' end

    local function currentWant()
        local w = {}
        for _, k in ipairs(WANT_KEYS) do if C[k] then w[k] = true end end
        return w
    end

    local function worldInfo()
        local tdata
        pcall(function() tdata = TeleportSvc:GetLocalPlayerTeleportData() end)
        local id = workspace:GetAttribute('BW_WorldName')
        if type(id) ~= 'string' and type(tdata) == 'table' and type(tdata.w) == 'string' then id = tdata.w end
        return id, workspace:GetAttribute('BW_ServerName')
    end

    local function save()
        if not isWorld() or leaving or pending then return end
        local ch = player.Character
        local hum = ch and ch:FindFirstChildOfClass('Humanoid')
        if not (ch and ch:FindFirstChild('HumanoidRootPart') and hum and hum.Health > 0) then return end
        local want = currentWant()
        local worldId, serverName = worldInfo()
        lastState = {
            v = 1, armed = (C.AutoRejoin and next(want) ~= nil) and true or false,
            at = os.time(), placeId = game.PlaceId, jobId = game.JobId,
            worldId = worldId, serverName = serverName, want = want,
            lobbyPlaceId = LOBBY_PLACE_ID, lobbyConfirmed = true,
        }
        writeJson(STATE_FILE, lastState)
    end

    local function markDeparted()
        local s = readJson(STATE_FILE)
        if s and s.armed then s.departed = true; s.departedAt = os.time(); writeJson(STATE_FILE, s) end
    end

    local function disarm()
        local s = readJson(STATE_FILE)
        if s then s.armed = false; writeJson(STATE_FILE, s) end
    end

    ----------------------------------------------------------------
    -- re-run command, queued for the next teleport
    local function resolveCmd()
        local s = readText(CMD_FILE)
        if s then s = s:gsub('^%s+', ''):gsub('%s+$', '') end
        if s and s ~= '' then return s end
        if type(genv.MNGO_RERUN) == 'string' and genv.MNGO_RERUN ~= '' then return genv.MNGO_RERUN end
        return nil
    end

    local function queueStub()
        if queued then return true end
        local cmd = resolveCmd()
        if not cmd then return false end
        local q
        for _, name in ipairs({ 'queue_on_teleport', 'queueonteleport' }) do
            local ok, f = pcall(function() return (rawget(genv, name)) or getfenv()[name] end)
            if ok and type(f) == 'function' then q = f break end
        end
        if not q then return false end
        -- the script can hit capability errors while the new server is still settling: wait for the game, then retry a few times
        local wrapped = "task.spawn(function() if not game:IsLoaded() then game.Loaded:Wait() end\n"
            .. "for i = 1, 6 do task.wait(i == 1 and 5 or 8)\n"
            .. "local ok = pcall(function()\n" .. cmd .. "\nend)\n"
            .. "if ok and getgenv().MNGO_DEBUG then break end end end)"
        local ok = pcall(q, wrapped)
        if ok then queued = true end
        return ok
    end

    local function fetchLobbyPlace()
        if lobbyPlaceId or game.GameId == 0 then return end   -- known from the lobby itself, no lookup needed
        task.spawn(function()
            local ok, body = pcall(function()
                return game:HttpGet(('https://games.roblox.com/v1/games?universeIds=%d'):format(game.GameId))
            end)
            if not ok then return end
            local okj, d = pcall(HttpService.JSONDecode, HttpService, body)
            if okj and type(d) == 'table' and type(d.data) == 'table' and d.data[1] then
                lobbyPlaceId = tonumber(d.data[1].rootPlaceId)
            end
        end)
    end

    ----------------------------------------------------------------
    -- connection lost: teleport back to the lobby with backoff
    local function lost(reason)
        if not running or not C.AutoRejoin or busy or pending then return end
        busy = true
        F.rejoinBusy = true
        save()
        leaving = true
        markDeparted()
        task.spawn(function()
            local state = lastState or readJson(STATE_FILE) or {}
            if not state.armed then
                setStatus('connection lost, nothing was running, not rejoining')
                busy = false; F.rejoinBusy = false
                return
            end
            if not queueStub() then
                notify('auto rejoin: no re-run command set, the script will not come back by itself', 8)
            end
            for i, wait in ipairs(BACKOFF) do
                if not running or not C.AutoRejoin then break end
                setStatus(('connection lost (%s). rejoin %d/%d in %d s'):format(tostring(reason):sub(1, 60), i, #BACKOFF, wait))
                task.wait(wait)
                local target = LOBBY_PLACE_ID
                tpFailed = nil
                local ok, err = pcall(function() TeleportSvc:Teleport(target, player) end)
                if not ok then tpFailed = tostring(err) end
                local t0 = os.clock()
                while running and os.clock() - t0 < TELEPORT_WAIT and not tpFailed do task.wait(0.5) end
                if tpFailed and tostring(tpFailed):find('Flooded') then task.wait(15) end
                log('WARN', 'rejoin attempt ' .. i .. ' did not leave: ' .. tostring(tpFailed))
            end
            setStatus('gave up after ' .. #BACKOFF .. ' attempts. rejoin by hand')
            notify('auto rejoin gave up. join the game by hand', 10)
            busy = false; F.rejoinBusy = false; leaving = false
        end)
    end

    local function looksLost(msg)
        msg = tostring(msg or ''):lower()
        local conn = game:GetService('NetworkClient'):FindFirstChildOfClass('ClientReplicator')
        if not conn then return true end
        return msg:find('kick') or msg:find('disconnect') or msg:find('shut') or msg:find('lost connection')
            or msg:find('connection') or msg:find('restart') or msg:find('error code: 2') ~= nil
    end

    ----------------------------------------------------------------
    -- lobby leg: ask the game's world door for the saved world
    -- [LobbyNet.fire('JoinWorld', worldId) | worldId = official id string such as "pvp-088" | read from
    --  ReplicatedStorage.BadWaveLobby.Client.ServerBrowser (join()) and BadWaveLobby.LobbyNet, confirmed in the lobby 2026-12-17;
    --  the call itself has not been fired by this script yet]
    local lastJoinTry = 0
    local function tryJoinWorld(s)
        local LobbyNet, Worlds
        pcall(function()
            local lobby = RS:FindFirstChild('BadWaveLobby')
            LobbyNet = lobby and require(lobby:FindFirstChild('LobbyNet'))
            Worlds = require(RS.BadWave.Shared.Config.Worlds)
        end)
        if not LobbyNet or type(LobbyNet.fire) ~= 'function' or not (LobbyNet.REMOTES and LobbyNet.REMOTES.JoinWorld) then
            setStatus('lobby: JoinWorld not found here, join the world by hand')
            return false
        end
        if type(s.worldId) ~= 'string' or not (Worlds and Worlds.isOfficialId(s.worldId)) then
            setStatus('lobby: the saved world is not an official world id, join it by hand')
            return false
        end
        lastJoinTry = os.clock()
        local ok, err = pcall(LobbyNet.fire, 'JoinWorld', s.worldId)
        log('INFO', 'JoinWorld ' .. s.worldId .. ' sent: ' .. tostring(ok) .. ' ' .. tostring(err))
        return ok
    end

    local function waitUntil(fn, timeout)
        local t0 = os.clock()
        while running and os.clock() - t0 < timeout do
            local ok, v = pcall(fn)
            if ok and v then return true end
            task.wait(0.5)
        end
        return false
    end

    ----------------------------------------------------------------
    -- boot: after a rejoin, get back into the same world and switch the saved features on
    local function resumeFlow(s)
        if Toggles.AutoRejoin then Toggles.AutoRejoin:SetValue(true) end
        C.AutoRejoin = true
        if not game:IsLoaded() then game.Loaded:Wait() end
        local t0 = os.clock()
        setStatus('resuming: loaded, looking for world ' .. tostring(s.worldId))

        if game.PlaceId ~= s.placeId then
            local tries = 0
            while running and game.PlaceId ~= s.placeId do
                local waited = os.clock() - t0
                if waited > 900 then break end
                if waited > LOBBY_WAIT and os.clock() - lastJoinTry > (tries < 3 and JOIN_SPACING or 20) and tries < 40 then
                    tries += 1
                    setStatus(('lobby: joining %s (try %d)'):format(tostring(s.worldId), tries))
                    queued = false
                    local qok = queueStub()
                    log('INFO', 'lobby: re-run command queued before JoinWorld: ' .. tostring(qok))
                    tryJoinWorld(s)
                else
                    setStatus(('lobby: waiting for the game to rejoin %s (%d s)'):format(tostring(s.worldId), math.floor(waited)))
                end
                task.wait(1)
            end
            return    -- arriving in the world reruns the script, which resumes from the file
        end

        if not waitUntil(isWorld, 90) then
            pending = false
            setStatus('resume stopped: world data never appeared')
            return
        end
        local worldId = worldInfo()
        if s.worldId and worldId ~= s.worldId then
            pending = false
            setStatus(('resume skipped: you are in %s, the saved world was %s'):format(tostring(worldId), tostring(s.worldId)))
            notify('auto resume skipped: different world than before', 8)
            return
        end
        setStatus('resuming: waiting for your survivor')
        local ready = waitUntil(function()
            local ch = player.Character
            return player:GetAttribute('SurvivorLoaded') == true and ch and ch:FindFirstChild('HumanoidRootPart')
                and ch:FindFirstChildOfClass('Humanoid') and ch.Humanoid.Health > 0
        end, 240)
        if not ready then
            pending = false
            setStatus('resume stopped: character never loaded')
            notify('auto resume stopped: the character did not load in time', 8)
            return
        end
        task.wait(8)
        for _, k in ipairs(WANT_KEYS) do
            if s.want[k] and Toggles[k] then Toggles[k]:SetValue(true) end
        end
        pending = false
        D.resumes = (D.resumes or 0) + 1
        setStatus('resumed ' .. table.concat((function() local l = {} for k in pairs(s.want) do l[#l + 1] = k end return l end)(), ', '))
        notify('auto resume: back in ' .. tostring(s.worldId) .. ', features switched on', 6)
        save()
    end

    function F.resumeBoot()
        local s = readJson(STATE_FILE)
        if not s then return end
        if not s.armed or type(s.want) ~= 'table' or next(s.want) == nil then return end
        if os.time() - (tonumber(s.at) or 0) > MAX_AGE then return end
        -- same server instance is only a plain reload when we never left it (leaving and coming back keeps the job id)
        if s.jobId == game.JobId and not s.departed then return end
        pending = true
        task.spawn(function()
            local ok, err = pcall(resumeFlow, s)
            if not ok then pending = false; log('ERROR', 'resume: ' .. tostring(err)) end
        end)
    end

    function F.resumeTeardown()
    end

    ----------------------------------------------------------------
    -- UI
    Defaults.AutoRejoin = false
    pcall(function() SaveManager:SetIgnoreIndexes({ 'RejoinCmd' }) end)
    local rj = Tabs.Automation:AddLeftGroupbox('Auto rejoin and resume')
    rj:AddLabel('when the server restarts or kicks you, goes back to the game, rejoins the world you were in and switches the crafting route, auto farm and auto craft back on. needs a re-run command (below) or an executor autoexec file so the script loads again', true)
    statusLabel = rj:AddLabel('status: off', true)
    addToggle(rj, 'AutoRejoin', 'Auto rejoin and resume',
        'saves what is running every 5 s. unverified: the lobby join step (the lobby code is not visible from inside the world)',
        function()
            if C.AutoRejoin then
                ensureFolders(); fetchLobbyPlace()
                local queuedOk = queueStub()
                save()
                setStatus(queuedOk and 'armed, re-run command queued' or 'armed, but no re-run command is set (see below)')
            else
                disarm()
                setStatus('off')
            end
        end)
    rj:AddInput('RejoinCmd', {
        Default = resolveCmd() or '', Text = 'Re-run command', Finished = true,
        Placeholder = "loadstring(readfile('MNGO.lua'))()",
        Tooltip = 'the Lua line that starts MNGO the way you normally start it. saved to rejoin_cmd.txt next to your configs and queued with queue_on_teleport',
        Callback = function(v)
            ensureFolders()
            if type(writefile) == 'function' then pcall(writefile, CMD_FILE, tostring(v or '')) end
            queued = false
            if C.AutoRejoin then queueStub() end
        end,
    })
    rj:AddButton({ Text = 'Show saved state', Func = function()
        local s = readJson(STATE_FILE)
        if not s then notify('no saved state yet', 4) return end
        local keys = {}
        for k in pairs(s.want or {}) do keys[#keys + 1] = k end
        notify(('armed=%s world=%s want=%s saved %ds ago lobby=%s'):format(tostring(s.armed), tostring(s.worldId),
            table.concat(keys, ','), os.time() - (tonumber(s.at) or 0), tostring(s.lobbyPlaceId)), 10)
    end })
    rj:AddButton({ Text = 'Forget saved state', Func = function() disarm(); notify('saved resume state disarmed', 4) end })

    ----------------------------------------------------------------
    -- detectors and the periodic save
    connect(GuiService.ErrorMessageChanged, function()
        local msg = ''
        pcall(function() msg = GuiService:GetErrorMessage() end)
        if msg == '' then return end
        task.delay(2, function() if looksLost(msg) then lost(msg) end end)
    end)
    task.spawn(function()
        local ok, overlay = pcall(function()
            return CoreGui:WaitForChild('RobloxPromptGui', 10):WaitForChild('promptOverlay', 10)
        end)
        if ok and overlay then
            connect(overlay.ChildAdded, function(child)
                if child.Name == 'ErrorPrompt' then lost('error prompt') end
            end)
        end
    end)
    connect(game:GetService('NetworkClient').ChildRemoved, function(child)
        if child.ClassName == 'ClientReplicator' then task.delay(3, function() lost('network client closed') end) end
    end)
    connect(TeleportSvc.TeleportInitFailed, function(_, result, msg) tpFailed = tostring(result) .. ' ' .. tostring(msg) end)
    connect(player.OnTeleport, function(state)
        if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then
            if C.AutoRejoin or pending then queueStub() end
            if C.AutoRejoin and not pending and not leaving then save() end
            leaving = true
            if C.AutoRejoin or pending then markDeparted() end
            task.delay(60, function() leaving = false end)   -- a failed teleport leaves us here: resume saving
        end
    end)
    task.spawn(function()
        while running do
            task.wait(5)
            if C.AutoRejoin and not pending and not busy then save() end
        end
    end)
end)()

--==================================================================
--  SURVIVAL TRIPS: find water (and later food), drink, walk back
--==================================================================
;(function()
    local PathfindingService = game:GetService('PathfindingService')
    local Terrain = workspace.Terrain
    local DrinkSwimRules
    pcall(function() DrinkSwimRules = require(RS.BadWave.Shared.DrinkSwimRules) end)
    local statusLabel
    local lastFail = {}
    local tripGen = 0

    Defaults.AutoFindWater = false
    Defaults.WaterScanRadius = 250
    Defaults.SurviveReturn = true
    C.AutoFindWater, C.WaterScanRadius, C.SurviveReturn = false, 250, true

    local function me2()
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass('Humanoid')
        local root = char and char:FindFirstChild('HumanoidRootPart')
        return char, hum, root
    end
    local function setStatus(text)
        F.surviveText = text
        if statusLabel then pcall(function() statusLabel:SetText('status: ' .. text) end) end
    end
    local function pct(a, b)
        local v, m = player:GetAttribute(a), player:GetAttribute(b)
        if type(v) ~= 'number' or type(m) ~= 'number' or m <= 0 then return nil end
        return v / m * 100
    end
    local function usable()
        local _, hum, root = me2()
        return root ~= nil and hum ~= nil and hum.Health > 0 and not hum.Sit and hum.SeatPart == nil
            and player:GetAttribute('RidingId') == nil
    end
    local function footOf(root, hum)
        return root.Position - Vector3.new(0, (hum and hum.HipHeight or 2) + root.Size.Y / 2, 0)
    end

    -- the game's own client-side drink test (DrinkSwimRules.drinkSpot): water within reach of the feet in the look direction
    local function spotOk(foot, dir)
        if not DrinkSwimRules or type(DrinkSwimRules.drinkSpot) ~= 'function' then return false end
        local ok, v = pcall(DrinkSwimRules.drinkSpot, foot, dir, false)
        return ok and v == true
    end

    ----------------------------------------------------------------
    -- walking (own pathfinding over the shared stepped walker)
    local function walkTo(gen, pos, stop, swim)
        local _, _, root = me2()
        if not root then return false end
        local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
        local function near(a) return flat(a, pos) <= stop + 1.5 and math.abs(a.Y - pos.Y) <= 7 end
        if near(root.Position) then return true end
        local reachable = false
        for _, radius in ipairs({ 2, 1, 0.5 }) do
            local _, hum2, root2 = me2()
            if not root2 or not hum2 or hum2.Health <= 0 then return false end
            if near(root2.Position) then return true end
            local pts = {}
            local path = PathfindingService:CreatePath({ AgentRadius = radius, AgentHeight = 5, AgentCanJump = true, Costs = { Water = 8 } })
            local okp = pcall(function() path:ComputeAsync(root2.Position, pos) end)
            if okp and path.Status == Enum.PathStatus.Success then
                pts = path:GetWaypoints()
                reachable = true
            else
                -- no route: only a short straight hop on the same level is worth trying
                local d = root2.Position - pos
                if Vector3.new(d.X, 0, d.Z).Magnitude > 12 or math.abs(d.Y) > 5 then continue end
                pts = { { Position = pos, Action = Enum.PathWaypointAction.Walk } }
                reachable = true
            end
            local stuck = false
            for i, wp in ipairs(pts) do
                if gen ~= tripGen or not usable() then F.cancelWalk() return false end
                if i > 1 or #pts == 1 then
                    if wp.Action == Enum.PathWaypointAction.Jump then hum2.Jump = true end
                    F.walkTo(wp.Position, 2.5, 10)
                    while F.feat.walk and gen == tripGen do
                        if not usable() then F.cancelWalk() return false end
                        task.wait(0.08)
                    end
                    if F.feat.walkStuck and os.clock() - F.feat.walkStuck < 1.5 then
                        F.feat.walkStuck = nil
                        stuck = true
                        break
                    end
                end
            end
            if not stuck then break end
        end
        local _, _, r2 = me2()
        return r2 ~= nil and near(r2.Position), reachable and 'walked' or 'nopath'
    end

    ----------------------------------------------------------------
    -- water: scan the terrain voxels around us for water surface, then find a standing spot the game accepts
    -- [Terrain:ReadVoxels(region, 4) material grid, same call the game's WaterTerrain uses | DrinkSwimRules.drinkSpot as the validator |
    --  Balance.Water.Drinking read live 2026-12-18: EdgeReach 2, ProbeHeights -0.5/0.3/1.2/2.2, salt water drinkable, DrinkCooldown 0.5]
    local function findWaterSpots(gen, root, hum, radius)
        local pos = root.Position
        local cx, cy, cz = math.floor(pos.X / 4) * 4, math.floor(pos.Y / 4) * 4, math.floor(pos.Z / 4) * 4
        local reg = Region3.new(Vector3.new(cx - radius, cy - 100, cz - radius), Vector3.new(cx + radius, cy + 100, cz + radius)):ExpandToGrid(4)
        local okR, mats = pcall(function() return Terrain:ReadVoxels(reg, 4) end)
        if not okR or not mats then return {} end
        local size = mats.Size
        local min = reg.CFrame.Position - reg.Size / 2
        local cells, edges = {}, {}
        for x = 1, size.X do
            local col = mats[x]
            for y = 1, size.Y do
                local row = col[y]
                for z = 1, size.Z do
                    if row[z] == Enum.Material.Water then
                        local above = y < size.Y and col[y + 1][z] or Enum.Material.Air
                        if above ~= Enum.Material.Water then
                            local wp = min + Vector3.new((x - 0.5) * 4, (y - 0.5) * 4, (z - 0.5) * 4)
                            cells[#cells + 1] = { p = wp, d = (wp - pos).Magnitude }
                        end
                        local W = Enum.Material.Water
                        local edge = (x > 1 and col and mats[x - 1][y][z] ~= W) or (x < size.X and mats[x + 1][y][z] ~= W)
                            or (z > 1 and row[z - 1] ~= W) or (z < size.Z and row[z + 1] ~= W) or (y > 1 and col[y - 1][z] ~= W)
                        if edge then
                            local wp = min + Vector3.new((x - 0.5) * 4, (y - 0.5) * 4, (z - 0.5) * 4)
                            edges[#edges + 1] = { p = wp, d = (wp - pos).Magnitude }
                        end
                    end
                end
            end
            if x % 6 == 0 then task.wait() if gen ~= tripGen then return {} end end
        end
        table.sort(cells, function(a, b) return a.d < b.d end)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { player.Character }
        params.IgnoreWater = true
        local out, tested = {}, 0
        for _, c in ipairs(cells) do
            if #out >= 6 or tested > 250 then break end
            tested += 1
            for _, ringR in ipairs({ 4, 6 }) do
                for k = 0, 7 do
                    local ang = k * math.pi / 4
                    local off = Vector3.new(math.cos(ang), 0, math.sin(ang)) * ringR
                    local hit = workspace:Raycast(c.p + off + Vector3.new(0, 30, 0), Vector3.new(0, -70, 0), params)
                    if hit and math.abs(hit.Position.Y - c.p.Y) <= 8 then
                        local toWater = Vector3.new(-off.X, 0, -off.Z).Unit
                        if spotOk(hit.Position, toWater) then
                            out[#out + 1] = { stand = hit.Position, face = toWater, water = c.p, d = (hit.Position - pos).Magnitude }
                            break
                        end
                    end
                end
                if #out > 0 and out[#out].water == c.p then break end
            end
            if tested % 25 == 0 then task.wait() end
        end
        -- built water: reservoirs with water in them and watered pipe taps (the game offers "Drink / Fill" at these)
        pcall(function()
            for _, chunk in ipairs(workspace.BadWaveStructures:GetChildren()) do
                for _, m in ipairs(chunk:GetChildren()) do
                    local kind = m:GetAttribute('Kind')
                    local good = (kind == 'reservoir' and (tonumber(m:GetAttribute('WaterLevel')) or 0) > 0) or (kind == 'pipe_tap' and m:GetAttribute('Watered') == true)
                    if good then
                        local pv = m:GetPivot().Position
                        local d = (pv - pos).Magnitude
                        if d <= radius * 1.5 then out[#out + 1] = { stand = pv, face = nil, water = pv, d = d, tap = true } end
                    end
                end
            end
        end)
        table.sort(out, function(a, b) return a.d < b.d end)
        if #out == 0 then
            -- no shore with solid footing: wade or swim straight into the nearest water (the game allows drinking while swimming)
            table.sort(edges, function(a, b) return a.d < b.d end)
            for _, e in ipairs(edges) do
                local apart = true
                for _, o in ipairs(out) do if (o.stand - e.p).Magnitude < 28 then apart = false break end end
                if apart then
                    out[#out + 1] = { stand = e.p, face = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z), water = e.p, d = e.d, swim = true }
                    if #out >= 8 then break end
                end
            end
        end
        return out
    end

    local function drinkLoop(gen)
        local last = pct('Water', 'MaxWater') or 0
        local flat = 0
        for _ = 1, 8 do
            if gen ~= tripGen then return false end
            F.fire('Drink')
            F.feat.drinkSeen = (F.feat.drinkSeen or 0) + 1
            task.wait(0.8)
            local now = pct('Water', 'MaxWater') or last
            if now >= 97 then return true, now end
            if now <= last + 0.5 then flat += 1 else flat = 0 end
            last = now
            if flat >= 3 then return false, now end
        end
        return (pct('Water', 'MaxWater') or 0) >= 90, pct('Water', 'MaxWater')
    end

    local function faceAndDrink(gen, face)
        local _, hum, root = me2()
        if not root then return false end
        if face then root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.new(face.X, 0, face.Z)) end
        local cam = workspace.CurrentCamera
        if face and cam and not C.Freecam then
            local camPos = cam.CFrame.Position
            pcall(function() cam.CFrame = CFrame.lookAt(camPos, camPos + Vector3.new(face.X, -0.15, face.Z)) end)
        end
        task.wait(0.3)
        return drinkLoop(gen)
    end

    function F.findWaterNow(manual)
        if F.surviving then return false end
        local _, hum, root = me2()
        if not usable() then setStatus('cannot start: dead, seated or riding') return false end
        tripGen += 1
        local gen = tripGen
        F.surviving = 'looking for water'
        F.cancelWalk()
        local origin = root.Position
        task.spawn(function()
            local ok, err = pcall(function()
                local before = pct('Water', 'MaxWater') or 0
                -- already at water?
                local foot = footOf(root, hum)
                local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
                if spotOk(foot, look) then
                    setStatus('water is right here, drinking')
                    local done, now = drinkLoop(gen)
                    setStatus(('drank here: %d%% -> %d%%'):format(before, now or 0))
                    D.waterTrips = (D.waterTrips or 0) + 1
                    return
                end
                setStatus('scanning the terrain for water')
                local spots = findWaterSpots(gen, root, hum, C.WaterScanRadius)
                if gen ~= tripGen then return end
                if #spots == 0 then
                    setStatus('no water found within ' .. C.WaterScanRadius .. ' studs')
                    lastFail.water = os.clock()
                    if manual then F.notify('find water: nothing within ' .. C.WaterScanRadius .. ' studs', 5) end
                    return
                end
                local drankAny = false
                for i, s in ipairs(spots) do
                    if gen ~= tripGen then return end
                    setStatus(('walking to water %d studs away (%d/%d)'):format(s.d, i, #spots))
                    local arrived, why = walkTo(gen, s.stand, s.tap and 4 or (s.swim and 4 or 1.5), s.swim)
                    local _, hum3, root3 = me2()
                    D.waterLog = D.waterLog or {}
                    D.waterLog[#D.waterLog + 1] = ('spot %d swim=%s arrived=%s(%s) stand=%s at=%s state=%s'):format(i, tostring(s.swim), tostring(arrived), tostring(why),
                        tostring(s.stand), tostring(root3 and root3.Position), tostring(hum3 and hum3:GetState()))
                    if arrived then
                        local good, now = faceAndDrink(gen, s.face)
                        D.waterLog[#D.waterLog + 1] = ('drink good=%s water=%s here=%s'):format(tostring(good), tostring(now), tostring(root3 and spotOk(footOf(root3, hum3), s.face)))
                        setStatus(('drank: %d%% -> %d%%'):format(before, now or 0))
                        D.waterTrips = (D.waterTrips or 0) + 1
                        if good then drankAny = true break end
                        lastFail.water = os.clock()
                    end
                end
                if not drankAny and gen == tripGen then lastFail.water = os.clock() end
                if C.SurviveReturn and gen == tripGen and usable() then
                    setStatus('walking back')
                    walkTo(gen, origin, 4)
                    setStatus(drankAny and ('drank, back at the start (' .. tostring(D.waterTrips) .. ' trips)') or 'no reachable water, back at the start')
                end
            end)
            if not ok then log('ERROR', 'find water: ' .. tostring(err)); setStatus('error: ' .. tostring(err):sub(1, 80)) end
            F.cancelWalk()
            if tripGen == gen then F.surviving = nil end
        end)
        return true
    end

    function F.surviveCancel()
        tripGen += 1
        F.surviving = nil
        F.cancelWalk()
    end

    ----------------------------------------------------------------
    -- UI
    local sb = Tabs.Automation:AddRightGroupbox('Find water and food')
    sb:AddLabel('walks to the nearest drinkable water when thirst drops below the "Drink below" level above, drinks until full, then walks back. pauses the crafting route while it runs', true)
    statusLabel = sb:AddLabel('status: idle', true)
    addToggle(sb, 'AutoFindWater', 'Auto find water',
        'unverified: needs live tests in different terrain. uses the game\'s own drink test, salt water counts as drinkable on this server',
        function() if not C.AutoFindWater then F.surviveCancel(); setStatus('off') else setStatus('idle') end end)
    sb:AddSlider('WaterScanRadius', { Text = 'Water search radius', Default = Defaults.WaterScanRadius, Min = 60, Max = 500, Rounding = 0,
        Suffix = ' studs', Tooltip = 'how far around you the terrain is scanned for water' })
    Options.WaterScanRadius:OnChanged(function() C.WaterScanRadius = math.floor(Options.WaterScanRadius.Value + 0.5) end)
    addToggle(sb, 'SurviveReturn', 'Walk back afterwards', 'returns to where the trip started')
    sb:AddButton({ Text = 'Find water now', Func = function() F.findWaterNow(true) end, Tooltip = 'one trip right now, whatever your thirst is' })
    sb:AddButton({ Text = 'Stop trip', Func = function() F.surviveCancel(); setStatus('stopped') end })

    task.spawn(function()
        while running do
            task.wait(2)
            if C.AutoFindWater and not F.surviving and not F.rejoinBusy and usable() then
                local w = pct('Water', 'MaxWater')
                if w and w < C.DrinkBelow and os.clock() - (lastFail.water or -999) > 45 then
                    F.findWaterNow(false)
                end
            end
        end
    end)

    ----------------------------------------------------------------
    -- respawn escape: stash the pack, die on purpose, respawn with full stats, resume the work
    -- [remotes SelfRespawn, Respawn(region), RespawnBed(id) read from the game's GameMenu/DeathScreen decompile 2026-12-17 | Balance.Respawn.Delay=5, StatFraction=1]
    Defaults.RespawnEscape = false
    Defaults.RespawnHp = 20
    Defaults.RespawnOnStarve = false
    Defaults.RespawnStash = true
    Defaults.RespawnRestore = true
    Defaults.RespawnBedId = ''
    C.RespawnEscape, C.RespawnHp, C.RespawnOnStarve, C.RespawnStash, C.RespawnBedId, C.RespawnRestore = false, 20, false, true, '', true
    local respGen, respLast, respStatus = 0, -999, nil
    local IC, SpawnRegions, Balance, Net2
    pcall(function() IC = require(RS.BadWave.Client.InventoryUI) end)
    pcall(function() SpawnRegions = require(RS.BadWave.Shared.SpawnRegions) end)
    pcall(function() Balance = require(RS.BadWave.Shared.Config.Balance) end)

    -- beds: owned bed parts in workspace.BadWaveContainers (Title = the name you gave it, ContainerId = the id RespawnBed takes)
    -- [attrs read live 2026-12-18: ContainerId, Title, BedKind=bed, Owner, StructId=struct.simple_bed] plus the death screen's bed list for beds not streamed in
    local bedCache = {}
    local bedLabels, bedByLabel = {}, {}
    local AUTO_LABEL = 'Auto: bed nearest to my crafters'
    local function bedLabel(b) return ('%s (%d)'):format(b.name ~= '' and b.name or 'Bed', b.id) end
    local function refreshBedDropdown()
        local list = {}
        for _, b in pairs(bedCache) do list[#list + 1] = b end
        table.sort(list, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
        bedLabels, bedByLabel = { AUTO_LABEL }, {}
        for _, b in ipairs(list) do
            local l = bedLabel(b)
            bedLabels[#bedLabels + 1] = l
            bedByLabel[l] = b
        end
        if Options.RespawnBedPick then
            pcall(function()
                Options.RespawnBedPick:SetValues(bedLabels)
                local cur = Options.RespawnBedPick.Value
                if not cur or (cur ~= AUTO_LABEL and not bedByLabel[cur]) then Options.RespawnBedPick:SetValue(AUTO_LABEL) end
            end)
        end
    end
    function F.scanBeds()
        local n = 0
        for _, m in ipairs(workspace:GetDescendants()) do
            if m:IsA('BasePart') and m.Name == 'Bed' and m:GetAttribute('BedKind') and m:GetAttribute('Owner') == player:GetAttribute('BW_Owner') then
                local id = m:GetAttribute('ContainerId')
                if type(id) == 'number' then
                    local old = bedCache[id]
                    bedCache[id] = { id = id, name = tostring(m:GetAttribute('Title') or ''), x = m.Position.X, y = m.Position.Y, z = m.Position.Z,
                        mine = (old and old.mine) or nil }
                    n += 1
                end
            end
        end
        refreshBedDropdown()
        return n
    end
    local function mergeBedList(beds)
        for _, b in ipairs(beds or {}) do
            if type(b.id) == 'number' and type(b.x) == 'number' and type(b.z) == 'number' then
                local old = bedCache[b.id]
                bedCache[b.id] = { id = b.id, name = tostring(b.name or (old and old.name) or ''), x = b.x, y = old and old.y, z = b.z, wait = b.wait }
            end
        end
        refreshBedDropdown()
    end
    -- the bed closest to where you craft: the crafter spots, else any recorded spot, else where you died
    local function craftRefPoints(deathPos)
        local pts = {}
        for _, kind in ipairs({ 'crafter', 'supply', 'output' }) do
            for _, sp in ipairs(F.routeSpots or {}) do
                if sp.on and sp.kind == kind and type(sp.x) == 'number' then pts[#pts + 1] = Vector3.new(sp.x, sp.y or 0, sp.z) end
            end
            if #pts > 0 then break end
        end
        if #pts == 0 and deathPos then pts[1] = deathPos end
        return pts
    end
    local function pickBed(beds, deathPos)
        local pts = craftRefPoints(deathPos)
        if #pts == 0 then return nil end
        local best, bestD
        for _, b in ipairs(beds or {}) do
            if type(b.id) == 'number' and type(b.x) == 'number' and type(b.z) == 'number' and (b.wait or 0) <= 0 then
                for _, p in ipairs(pts) do
                    local d = math.sqrt((b.x - p.X) ^ 2 + (b.z - p.Z) ^ 2)
                    if not bestD or d < bestD then bestD, best = d, b.id end
                end
            end
        end
        return best, bestD
    end

    local function rsStatus(t)
        F.respawnText = t
        if respStatus then pcall(function() respStatus:SetText('status: ' .. t) end) end
    end
    local function countOf(t) local n = 0 for _ in pairs(t or {}) do n += 1 end return n end
    local function packStacks()
        local s = IC and IC.snapshot and IC.snapshot()
        local n = 0
        if s and type(s.c) == 'table' then
            for _, cont in ipairs({ 'equip', 'hotbar', 'inv' }) do n += countOf(s.c[cont]) end
        end
        return n, s
    end

    -- opens `id` and returns true only when the game's snapshot says that box is the open one (other scripts and the game
    -- itself can open boxes in between, so this is checked right before every transfer)
    local function ensureBox(id)
        for _ = 1, 3 do
            local s = IC.snapshot()
            if s and s.ext and s.ext.id == id then return true end
            F.fire('CloseContainer')
            task.wait(0.5)
            F.fire('OpenContainer', id)
            local t0 = os.clock()
            while os.clock() - t0 < 3 do
                local s2 = IC.snapshot()
                if s2 and s2.ext and s2.ext.id == id then task.wait(0.3) return true end
                task.wait(0.15)
            end
        end
        return false
    end

    local function holdContentScan(hold)
        local M = getgenv().MNGO_DEBUG
        local T = M and M.Toggles and M.Toggles.ShowContents
        if not T then return end
        if hold then
            F.respawnHeldScan = F.respawnHeldScan or T.Value
            if T.Value then pcall(function() T:SetValue(false) end) end
        else
            if F.respawnHeldScan then pcall(function() T:SetValue(true) end) end
            F.respawnHeldScan = nil
        end
    end

    -- stepped teleport: hops of at most 28 studs, 1.1 s apart (measured live 2026-12-18: 30 studs per hop at 1 s gaps and 40 at 1 s were kept
    -- by the server, 60 studs in one jump and 40 studs every 0.5 s were pulled back). collisions do not matter for a CFrame hop.
    -- A chain of ~80 hops at ~25 studs/s (90 s straight) got the player kicked ("disconnected for unusual activity", 2026-12-18 01:47 UTC),
    -- so a trip is now slower, rests, and is capped; farther boxes are not used at all.
    local HOP_STUDS, HOP_GAP, HOP_REST_EVERY, HOP_REST, HOP_MAX_TRIP = 20, 1.1, 4, 3, 160
    -- the server pulls a hop back when it lands inside geometry (seen live 2026-12-18 inside the sealed base), so each hop lands on the
    -- free spot (nothing overlapping the body) that gets closest to the target
    -- Both kicks ("disconnected for unusual activity", 01:47 and 02:00 UTC on 2026-12-18) came during hop tests, and Dave saw the character
    -- end up deep underground: parts were checked but TERRAIN was not, so hops landed inside the seabed and the body sank. A landing spot
    -- now has to be free of parts AND terrain, and have a floor (part or terrain) or water within 7 studs below.
    local TerrainSvc = workspace.Terrain
    local function terrainSolid(p)
        local ok, solid = pcall(function()
            local region = Region3.new(p - Vector3.new(2, 3, 2), p + Vector3.new(2, 3, 2)):ExpandToGrid(4)
            local mats, occ = TerrainSvc:ReadVoxels(region, 4)
            local size = mats.Size
            for x = 1, size.X do for y = 1, size.Y do for z = 1, size.Z do
                local m = mats[x][y][z]
                if m ~= Enum.Material.Air and m ~= Enum.Material.Water and occ[x][y][z] > 0.3 then return true end
            end end end
            return false
        end)
        return (not ok) or solid     -- cannot read it = do not land there
    end
    local function bodyFree(p, char)
        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = { char }
        for _, h in ipairs(workspace:GetPartBoundsInBox(CFrame.new(p), Vector3.new(3, 5.2, 3), op)) do
            if h.CanCollide then return false end
        end
        if terrainSolid(p) then return false end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { char }
        if workspace:Raycast(p, Vector3.new(0, -7, 0), rp) then return true end   -- part or terrain surface below
        -- open water below is fine (swimming), open air is not
        local okw, wet = pcall(function()
            local region = Region3.new(p - Vector3.new(2, 3, 2), p + Vector3.new(2, 1, 2)):ExpandToGrid(4)
            local mats = TerrainSvc:ReadVoxels(region, 4)
            for x = 1, mats.Size.X do for y = 1, mats.Size.Y do for z = 1, mats.Size.Z do
                if mats[x][y][z] == Enum.Material.Water then return true end
            end end end
            return false
        end)
        return okw and wet
    end
    local function pickHop(root, char, target, bad)
        local from = root.Position
        local delta = target - from
        local dist = delta.Magnitude
        local base = Vector3.new(delta.X, 0, delta.Z)
        if base.Magnitude < 0.01 then base = Vector3.new(0, 0, 1) end
        base = base.Unit
        local best, bestD = nil, dist - 2.5
        for _, len in ipairs({ HOP_STUDS, 16, 12, 8, 5 }) do
            local l = math.min(len, dist)
            for _, yaw in ipairs({ 0, 25, -25, 50, -50, 80, -80 }) do
                local dir = (CFrame.Angles(0, math.rad(yaw), 0) * CFrame.new(base)).Position
                for _, dy in ipairs({ 0, 3, -3, 6 }) do
                    local p = from + dir * l + Vector3.new(0, dy, 0)
                    local dd = (target - p).Magnitude
                    local skip = false
                    for _, b in ipairs(bad or {}) do if (b - p).Magnitude < 2.5 then skip = true break end end
                    if not skip and dd < bestD and bodyFree(p, char) then best, bestD = p, dd end
                end
            end
            if best and bestD < dist - math.min(len, dist) * 0.6 then break end
        end
        return best
    end
    local function hopTo(gen, pos, stop)
        local char, hum, root = me2()
        if not root then return false end
        if (pos - root.Position).Magnitude > HOP_MAX_TRIP then return false, 'too far for a safe trip' end
        local hops, stuck, bad = 0, 0, {}
        local floorY = math.min(root.Position.Y, pos.Y) - 9      -- never accept being lower than the start or the target by more than this
        local lastGood = root.CFrame
        for _ = 1, 24 do
            if gen ~= respGen then return false end
            char, hum, root = me2()
            if not root or not hum or hum.Health <= 0 then return false end
            local dist = (pos - root.Position).Magnitude
            if dist <= (stop or 4) then return true end
            local nextP = (dist <= HOP_STUDS and bodyFree(pos, char) and #bad == 0) and pos or pickHop(root, char, pos, bad)
            if not nextP then
                if dist <= 10 then return true end   -- close enough to open the box; ensureBox checks for real
                return false, 'no free spot to land on'
            end
            local before = root.Position
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = CFrame.new(nextP) * (root.CFrame - root.CFrame.Position)
            hops += 1
            task.wait(HOP_GAP)
            if root.Position.Y < floorY then   -- sank: put the body back where it was safe and give up the trip
                root.AssemblyLinearVelocity = Vector3.zero
                root.CFrame = lastGood
                F.notify('hop trip aborted: the character sank below the safe height', 6)
                return false, 'sank below the safe height'
            end
            lastGood = root.CFrame
            if (root.Position - before).Magnitude < 1.5 then
                stuck += 1
                bad[#bad + 1] = nextP   -- pulled back: never land there again on this trip
                if stuck >= 4 then return false, 'the server keeps pulling me back' end
            else
                stuck = 0
            end
            if hops % HOP_REST_EVERY == 0 then task.wait(HOP_REST) end
        end
        return false
    end

    -- empties equipment, hotbar and pack into the nearest known box of yours that has room.
    -- returns ok, reason, manifest (what was where) and the box (id, position)
    local function stashPack(gen)
        local n = packStacks()
        if n == 0 then return true, 'pack already empty', {} end
        local _, hum, root = me2()
        if not root then return false, 'no character' end
        local mem = getgenv().MNGO_DEBUG and getgenv().MNGO_DEBUG.contMem or {}
        local cands = {}
        local myOwner = player:GetAttribute('BW_Owner')
        for _, m in ipairs(workspace:GetDescendants()) do
            local cid = m:GetAttribute('ContainerId')
            -- only Vaults take every kind of item (tech storage boxes, fabricators and smithies refuse most of it, and a billboard has a slot list too)
            if type(cid) == 'number' and (m:IsA('Model') or m:IsA('BasePart')) and m:GetAttribute('StructId') == 'struct.vault'
                and m:GetAttribute('Owner') == myOwner then
                local info = mem[cid]
                if not info or (info.slots or 0) - (info.used or 0) >= n + 2 then
                    local ok, pv = pcall(function() return m:GetPivot().Position end)
                    if ok and (pv - root.Position).Magnitude <= HOP_MAX_TRIP then cands[#cands + 1] = { m = m, id = cid, d = (pv - root.Position).Magnitude, pos = pv, known = info ~= nil } end
                end
            end
        end
        table.sort(cands, function(a, b)
            if a.known ~= b.known then return a.known end   -- boxes whose free slots were read come first
            return a.d < b.d
        end)
        if #cands == 0 then return false, 'none of your storage boxes is streamed in near you' end
        local pick
        holdContentScan(true)
        for ci = 1, math.min(2, #cands) do
            local cand = cands[ci]
            local _, _, r2 = me2()
            if r2 and (cand.pos - r2.Position).Magnitude > 11 then
                rsStatus(('going %d studs to a box to stash your things'):format((cand.pos - r2.Position).Magnitude))
                local arrived = hopTo(gen, cand.pos + Vector3.new(0, 3, 4), 4)
                if gen ~= respGen then holdContentScan(false) return false, 'cancelled' end
                if not arrived then continue end
            end
            if ensureBox(cand.id) then
                local se = IC.snapshot().ext
                local free = se and ((se.size or 0) - countOf(se.entries)) or 0
                if free >= n + 2 then pick = cand break end
                F.fire('CloseContainer')
                task.wait(0.4)
            end
        end
        if not pick then holdContentScan(false) return false, 'no vault would open (tried ' .. math.min(2, #cands) .. ')' end
        F.respawnPick = pick.id
        local manifest = { box = pick.id, pos = { pick.pos.X, pick.pos.Y, pick.pos.Z }, equip = {}, hotbar = {}, inv = {}, done = {} }
        local snap0 = IC.snapshot()
        for _, cont in ipairs({ 'equip', 'hotbar', 'inv' }) do
            for slot, e in pairs(snap0.c[cont] or {}) do
                if type(e) == 'table' then manifest[cont][#manifest[cont] + 1] = { slot = slot, i = e.i, q = e.q or 1 } end
            end
        end
        local problems = {}
        for _, cont in ipairs({ 'equip', 'hotbar', 'inv' }) do
            if #manifest[cont] > 0 then
                if not ensureBox(pick.id) then holdContentScan(false) return false, 'box did not open', manifest end
                F.fire('TransferAll', cont, 'ext')
                local t0 = os.clock()
                while os.clock() - t0 < 8 do
                    task.wait(0.3)
                    local s = IC.snapshot()
                    if countOf(s and s.c and s.c[cont]) == 0 then break end
                end
                local s = IC.snapshot()
                local left = countOf(s and s.c and s.c[cont])
                if left > 0 then problems[#problems + 1] = ('%s: %d stacks stayed'):format(cont, left) else manifest.done[cont] = true end
            end
        end
        F.fire('CloseContainer')
        task.wait(0.3)
        holdContentScan(false)
        local total = packStacks()
        if total > 0 then return false, 'left on you: ' .. table.concat(problems, ', ') .. ' (box ' .. tostring(pick.id) .. ')', manifest, true end
        return true, ('stashed %d stacks in container %s (%d equip, %d hotbar, %d pack)'):format(n, tostring(pick.id), #manifest.equip, #manifest.hotbar, #manifest.inv), manifest
    end

    -- takes the stashed items back out of the box (only what was stashed) and puts hotbar and equipment back in their slots
    local function restorePack(gen, manifest)
        if not manifest or not manifest.box then return true, 'nothing to restore' end
        local want = 0
        for _, cont in ipairs({ 'equip', 'hotbar', 'inv' }) do if manifest.done and manifest.done[cont] then want += #manifest[cont] end end
        if want == 0 then return true, 'nothing to restore' end
        local _, _, root = me2()
        local pos = Vector3.new(manifest.pos[1], manifest.pos[2], manifest.pos[3])
        if root and (root.Position - pos).Magnitude > 11 then
            rsStatus('walking back to the stash box')
            local arrived = hopTo(gen, pos + Vector3.new(0, 3, 4), 4)
            if gen ~= respGen then return false, 'cancelled' end
            if not arrived then return false, 'could not reach the stash box' end
        end
        holdContentScan(true)
        local missing = {}
        local function freeSlot(s, cont)
            local size = (s.sizes and s.sizes[cont]) or 300
            for i = 1, size do if not s.c[cont][i] then return i end end
        end
        -- `n` of item `id` from the box into the pack; returns how many arrived
        local function take(id, n)
            local got = 0
            while got < n do
                if not ensureBox(manifest.box) then break end
                local s = IC.snapshot()
                local slot, e
                for k, v in pairs(s.ext.entries or {}) do
                    if type(v) == 'table' and v.i == id and (not slot or (v.q or 1) > (e.q or 1)) then slot, e = k, v end
                end
                if not slot then break end
                local f = freeSlot(s, 'inv')
                if not f then break end
                local amt = math.min(n - got, e.q or 1)
                local before = 0
                for _, v in pairs(s.c.inv) do if v.i == id then before += v.q or 1 end end
                F.fire('MoveItem', 'ext', slot, 'inv', f, amt)
                local t0, ok = os.clock(), false
                while os.clock() - t0 < 3 do
                    task.wait(0.2)
                    local s2 = IC.snapshot()
                    local now = 0
                    for _, v in pairs(s2.c.inv) do if v.i == id then now += v.q or 1 end end
                    if now >= before + amt then ok = true break end
                end
                if not ok then break end
                got += amt
            end
            return got
        end
        -- equipment and hotbar first, each straight into its old slot
        for _, cont in ipairs({ 'equip', 'hotbar' }) do
            for _, it in ipairs((manifest.done and manifest.done[cont]) and manifest[cont] or {}) do
                if gen ~= respGen then holdContentScan(false) return false, 'cancelled' end
                local got = take(it.i, it.q)
                if got < it.q then missing[#missing + 1] = it.i .. ' (' .. cont .. ')' end
                if got > 0 then
                    local s = IC.snapshot()
                    local invSlot
                    for k, v in pairs(s.c.inv) do if v.i == it.i then invSlot = k break end end
                    if invSlot then
                        F.fire('MoveItem', 'inv', invSlot, cont, it.slot, got)
                        task.wait(0.5)
                        local s2 = IC.snapshot()
                        if not s2.c[cont][it.slot] then missing[#missing + 1] = it.i .. ' stayed in the pack (' .. cont .. ' slot ' .. it.slot .. ')' end
                    end
                end
            end
        end
        -- then the rest of the pack, by item and amount
        local need = {}
        for _, it in ipairs((manifest.done and manifest.done.inv) and manifest.inv or {}) do need[it.i] = (need[it.i] or 0) + it.q end
        for id, n in pairs(need) do
            if gen ~= respGen then holdContentScan(false) return false, 'cancelled' end
            local got = take(id, n)
            if got < n then missing[#missing + 1] = ('%s %d/%d'):format(id, got, n) end
        end
        F.fire('CloseContainer')
        task.wait(0.3)
        holdContentScan(false)
        if #missing > 0 then return false, 'not everything came back: ' .. table.concat(missing, ', ') end
        return true, ('took back %d stacks'):format(want)
    end

    local function waitAttr(name, want, timeout)
        local t0 = os.clock()
        while os.clock() - t0 < timeout do
            if player:GetAttribute(name) == want then return true end
            task.wait(0.2)
        end
        return false
    end

    F.landingOkDebug = function(p) local c = me2() return bodyFree(p, c), terrainSolid(p) end
    F.hopToDebug = function(pos, stop) respGen += 1 return hopTo(respGen, pos, stop or 4) end

    function F.respawnEscape(why, skipStash)
        if F.surviving or respGen < 0 then return false end
        if not usable() then rsStatus('cannot start: dead, seated or riding') return false end
        respGen += 1
        local gen = respGen
        respLast = os.clock()
        F.surviving = 'respawn escape'
        local want = {}
        for _, k in ipairs({ 'RouteOn', 'AutoFarm', 'AutoCraft' }) do if C[k] then want[#want + 1] = k end end
        task.spawn(function()
            local ok, err = pcall(function()
                F.cancelWalk()
                rsStatus('start: ' .. tostring(why))
                D.respawnLog = D.respawnLog or {}
                local function L(s) D.respawnLog[#D.respawnLog + 1] = s end
                L('why=' .. tostring(why) .. ' hp/food/water=' .. tostring(select(2, me2()) and select(2, me2()).Health) .. '/' .. tostring(player:GetAttribute('Food')) .. '/' .. tostring(player:GetAttribute('Water')))
                local manifest
                if C.RespawnStash and not skipStash then
                    local good, r, mf, partial = stashPack(gen)
                    manifest = mf
                    L('stash: ' .. tostring(good) .. ' ' .. tostring(r))
                    if not good then
                        if partial and mf then   -- part of it already went into the box: put that back before giving up
                            local rok, rwhy = restorePack(gen, mf)
                            L('undo: ' .. tostring(rok) .. ' ' .. tostring(rwhy))
                        end
                        rsStatus('stopped: could not stash the pack (' .. tostring(r) .. ')')
                        F.notify('respawn escape cancelled: ' .. tostring(r), 6)
                        return
                    end
                end
                if gen ~= respGen then return end
                for _, k in ipairs(want) do
                    C[k] = false
                    pcall(function() if Toggles[k] then Toggles[k]:SetValue(false) end end)
                end
                rsStatus('dying on purpose')
                local beds, deathPos
                local _, _, rootD = me2()
                deathPos = rootD and rootD.Position
                local conn = Net and Net.serverEvent('CreatorSync').OnClientEvent:Connect(function(p)
                    if type(p) == 'table' and type(p.beds) == 'table' then beds = p.beds end
                end)
                F.fire('SelfRespawn')
                if not waitAttr('Dead', true, 8) then
                    rsStatus('SelfRespawn did not kill the survivor (the game may ask for a confirm click)')
                    L('SelfRespawn: Dead never became true')
                    return
                end
                L('dead')
                task.wait(((Balance and Balance.Respawn and Balance.Respawn.Delay) or 5) + 1)
                if conn then conn:Disconnect() end
                if beds then mergeBedList(beds) end
                -- the bed you picked in the dropdown (or typed id); else the bed nearest to where you craft
                local bed = tonumber(C.RespawnBedId)
                local picked = Options.RespawnBedPick and bedByLabel[Options.RespawnBedPick.Value]
                if picked then bed = picked.id end
                if bed and beds then   -- the death screen only lists beds you can use
                    local okb = false
                    for _, b in ipairs(beds) do if b.id == bed and (b.wait or 0) <= 0 then okb = true end end
                    if not okb then L('chosen bed ' .. tostring(bed) .. ' not usable right now, falling back'); bed = nil end
                end
                if not bed then
                    local d
                    bed, d = pickBed(beds, deathPos)
                    L(('nearest bed to the crafting spots: %s at %s studs (%d beds listed)'):format(tostring(bed), tostring(d and math.floor(d)), beds and #beds or 0))
                end
                if bed then F.fire('RespawnBed', bed) else F.fire('Respawn', SpawnRegions and SpawnRegions.DEFAULT or 'halcyon') end
                L('respawn fired ' .. (bed and ('bed ' .. bed) or 'default region (no bed list received)'))
                if not waitAttr('Dead', false, 25) then
                    rsStatus('respawn answer never came (try the Respawn button on the death screen)')
                    return
                end
                task.wait(3)
                F.cancelWalk()
                L(('alive again food/water=%s/%s'):format(tostring(player:GetAttribute('Food')), tostring(player:GetAttribute('Water'))))
                if manifest and C.RespawnRestore then
                    rsStatus('going back for the stashed items')
                    local rok, rwhy = restorePack(gen, manifest)
                    L('restore: ' .. tostring(rok) .. ' ' .. tostring(rwhy))
                    if not rok then F.notify('respawn escape: ' .. tostring(rwhy), 8) end
                end
                rsStatus('respawned, resuming the work')
                F.surviving = nil
                for _, k in ipairs(want) do
                    C[k] = true
                    pcall(function() if Toggles[k] then Toggles[k]:SetValue(true) end end)
                end
                D.respawns = (D.respawns or 0) + 1
                rsStatus(('respawned (%d total), work resumed'):format(D.respawns))
            end)
            if not ok then log('ERROR', 'respawn escape: ' .. tostring(err)); rsStatus('error: ' .. tostring(err):sub(1, 80)) end
            if respGen == gen then F.surviving = nil end
        end)
        return true
    end

    local rg = Tabs.Automation:AddLeftGroupbox('Respawn escape')
    rg:AddLabel('when your health runs low (or you are starving) the script puts your pack into the nearest of your boxes, kills the survivor, respawns with full stats, and turns the route, farm and craft back on. each run drops only what the box could not hold', true)
    respStatus = rg:AddLabel('status: idle', true)
    addToggle(rg, 'RespawnEscape', 'Respawn escape', 'unverified end to end: needs one of your boxes with free slots within reach')
    rg:AddSlider('RespawnHp', { Text = 'Escape below health', Default = Defaults.RespawnHp, Min = 5, Max = 60, Rounding = 0, Suffix = '%' })
    Options.RespawnHp:OnChanged(function() C.RespawnHp = math.floor(Options.RespawnHp.Value + 0.5) end)
    addToggle(rg, 'RespawnOnStarve', 'Also when food or water is nearly empty', 'respawning refills food and water (Respawn.StatFraction = 1); use it when no water is reachable')
    addToggle(rg, 'RespawnStash', 'Stash everything first', 'equipment, hotbar and pack go into your nearest box. off = it all drops on the body')
    addToggle(rg, 'RespawnRestore', 'Fetch it back afterwards', 'walks back to the box, takes out only what was stashed and puts hotbar and equipment back in their slots')
    rg:AddDropdown('RespawnBedPick', { Values = { AUTO_LABEL }, Default = 1, Text = 'Respawn at bed',
        Tooltip = 'Auto = the bed closest to your crafting spots. beds show the name you gave them' })
    rg:AddButton({ Text = 'Scan my beds', Func = function() F.notify(('found %d beds'):format(F.scanBeds()), 3) end,
        Tooltip = 'reads the beds streamed in near you; beds far away are added after the first respawn' })
    rg:AddInput('RespawnBedName', { Default = '', Text = 'New name for the picked bed', Placeholder = 'Crafting base', Finished = false })
    rg:AddButton({ Text = 'Rename picked bed', Func = function()
        local b = bedByLabel[Options.RespawnBedPick.Value]
        local nm = tostring(Options.RespawnBedName.Value or ''):gsub('^%s+', ''):gsub('%s+$', '')
        if not b then return F.notify('pick a bed first (not Auto)', 3) end
        if nm == '' then return F.notify('type a name first', 3) end
        F.fire('BedAction', b.id, 'rename', nm)
        task.delay(1.2, function() F.scanBeds() end)
        F.notify('rename sent (you must be next to the bed)', 4)
    end, Tooltip = 'unverified: the server may require you to stand at the bed' })
    rg:AddButton({ Text = 'Respawn now', Func = function() F.respawnEscape('manual') end, Tooltip = 'stashes the pack, dies, respawns' })
    rg:AddButton({ Text = 'Cancel', Func = function() respGen += 1; F.surviving = nil; rsStatus('cancelled') end })

    task.delay(3, function() pcall(F.scanBeds) end)
    task.spawn(function()
        while running do
            task.wait(1)
            if C.RespawnEscape and not F.surviving and not F.rejoinBusy and usable() and os.clock() - respLast > 120 then
                local _, hum = me2()
                local hp = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth * 100 or 100
                local f, w = pct('Food', 'MaxFood'), pct('Water', 'MaxWater')
                if hp < C.RespawnHp then F.respawnEscape(('health %d%%'):format(hp))
                elseif C.RespawnOnStarve and ((f and f < 3) or (w and w < 3)) then F.respawnEscape('food/water nearly empty') end
            end
        end
    end)
end)()

--==================================================================
--  TEARDOWN (Library:Unload, the Unload key, or the overlay being destroyed)
--==================================================================
teardown = function()
    if not running then return end
    running = false
    pcall(function() RunService:UnbindFromRenderStep(AIM_BIND) end)
    pcall(function() RunService:UnbindFromRenderStep(ESP_BIND) end)
    pcall(function() RunService:UnbindFromRenderStep(FB_BIND) end)
    if type(genv.MNGO_HOOK) == 'table' then genv.MNGO_HOOK.handler = nil end
    genv.MNGO_UNLOAD = nil
    for _, c in ipairs(connections) do c:Disconnect() end
    table.clear(connections)
    if flyActive    then pcall(setFly,    false) end
    if noclipActive then pcall(setNoclip, false) end
    if phaseActive  then pcall(setPhase,  false) end
    if freecamActive then pcall(setFreecam, false) end
    pcall(F.featuresTeardown)
    pcall(F.resumeTeardown)
    pcall(function() RunService:UnbindFromRenderStep('MNGOInstantTurn') end)
    pcall(F.triggerRelease)
    pcall(function() RunService:UnbindFromRenderStep(FC_BIND) end)
    pcall(function() CAS:UnbindAction(FC_SINK) end)
    pcall(gfxRestoreAll)
    if demoTarget then pcall(function() demoTarget:Destroy() end); demoTarget = nil end
    table.clear(tracked)
    -- the shared __namecall layer cannot be removed; its handler is cleared so it passes everything through
    if GUI.Parent then GUI:Destroy() end
    print('[MNGO V52] unloaded')
end
Library:OnUnload(teardown)

--==================================================================
--  BOOT
--==================================================================
-- applies the autoload config (if one is marked); toggles fire OnChanged on load,
-- so graphics tweaks saved in the config are re-applied through queueGfx
SaveManager:LoadAutoloadConfig()
pcall(F.resumeBoot)

log('INFO', 'MNGO V52 ready.')
genv.MNGO_DEBUG = { D = D, tracked = tracked, contMem = contMem, capByStruct = capByStruct, idIndex = idIndex, C = C, Toggles = Toggles, Options = Options, Library = Library,
    freecamNudge = function(v) fcPos = fcPos + v end, F = F, feat = F.feat }  -- inspection handle
print(('[MNGO V52] loaded. silent %s'):format(D.hookInstalled and 'hook' or 'yaw'))
