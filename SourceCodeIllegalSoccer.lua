--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.2.0
-- PART 1/4: RUNTIME, LOCALE (EN/ID), HOOKGUARD, STORE & GAME BRIDGES
-- Compatible with Mobile (Arceus X, Delta, Codex) & PC Executors
--============================================================================
do
    if not game:IsLoaded() then
        pcall(function()
            game.Loaded:Wait()
        end)
    end

    local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G

    if type(GlobalEnv.LouisHub) == "table" and type(GlobalEnv.LouisHub.Destroy) == "function" then
        pcall(GlobalEnv.LouisHub.Destroy)
    end

    local function safeService(name, skipClone)
        local ok, service = pcall(function()
            return game:GetService(name)
        end)
        if not ok or not service then
            return nil
        end
        if not skipClone and type(cloneref) == "function" then
            local cOk, cloned = pcall(cloneref, service)
            if cOk and cloned then
                return cloned
            end
        end
        return service
    end

    local Players = safeService("Players")
    local RunService = safeService("RunService")
    local HttpService = safeService("HttpService")
    local ReplicatedStorage = safeService("ReplicatedStorage")
    local UserInputService = safeService("UserInputService")
    local GuiService = safeService("GuiService")

    if Players and not Players.LocalPlayer then
        local tWait = os.clock()
        while not Players.LocalPlayer and (os.clock() - tWait < 10) do
            task.wait(0.05)
        end
    end

    local function cloneTable(tbl)
        if type(table.clone) == "function" then
            return table.clone(tbl)
        end
        local copy = {}
        for k, v in pairs(tbl) do
            copy[k] = v
        end
        return copy
    end

    local function deepCopy(val)
        if type(val) ~= "table" then
            return val
        end
        local copy = {}
        for k, v in pairs(val) do
            copy[k] = deepCopy(v)
        end
        return copy
    end

    local function clearTable(tbl)
        if type(table.clear) == "function" then
            table.clear(tbl)
            return
        end
        for k in pairs(tbl) do
            tbl[k] = nil
        end
    end

    --========================================================================
    -- VIRTUAL MODULE REGISTRY (EXECUTOR-SAFE)
    --========================================================================
    local LouisHub = {
        Name = "Louis Hub",
        GameName = "Illegal Soccer",
        Version = "2.2.0",
        PartLoaded = { [1] = true },
        _factories = {},
        _cache = {},
        _cleanupCallbacks = {},
        _destroyed = false,
    }

    GlobalEnv.LouisHub = LouisHub

    function LouisHub.SafeService(name, skipClone)
        return safeService(name, skipClone)
    end

    function LouisHub.Define(path, factory)
        LouisHub._factories[path] = factory
        LouisHub._cache[path] = nil
    end

    function LouisHub.Require(path)
        local cached = LouisHub._cache[path]
        if cached ~= nil then
            return cached
        end
        local factory = LouisHub._factories[path]
        if not factory then
            error("[LouisHub] Module not registered: " .. tostring(path), 2)
        end
        local moduleResult = factory(LouisHub.Require, LouisHub)
        if moduleResult == nil then
            moduleResult = true
        end
        LouisHub._cache[path] = moduleResult
        return moduleResult
    end

    function LouisHub.HasModule(path)
        return LouisHub._factories[path] ~= nil
    end

    function LouisHub.OnDestroy(callback)
        if type(callback) == "function" then
            table.insert(LouisHub._cleanupCallbacks, callback)
        end
    end

    function LouisHub.Destroy()
        if LouisHub._destroyed then
            return
        end
        LouisHub._destroyed = true
        for i = #LouisHub._cleanupCallbacks, 1, -1 do
            pcall(LouisHub._cleanupCallbacks[i])
        end
        clearTable(LouisHub._cleanupCallbacks)
        clearTable(LouisHub._cache)
        if GlobalEnv.LouisHub == LouisHub then
            GlobalEnv.LouisHub = nil
        end
    end

    --========================================================================
    -- MODULE: Core/Janitor
    --========================================================================
    LouisHub.Define("Core/Janitor", function()
        local Janitor = {}
        Janitor.__index = Janitor

        local function cleanupItem(item, methodName)
            if item == nil then
                return
            end
            local t = typeof(item)
            if t == "RBXScriptConnection" then
                if item.Connected then
                    item:Disconnect()
                end
                return
            elseif t == "Instance" then
                item:Destroy()
                return
            elseif t == "thread" then
                pcall(task.cancel, item)
                return
            elseif t == "function" then
                item()
                return
            elseif type(item) == "table" then
                if methodName and type(item[methodName]) == "function" then
                    item[methodName](item)
                elseif type(item.Disconnect) == "function" then
                    item:Disconnect()
                elseif type(item.Destroy) == "function" then
                    item:Destroy()
                elseif type(item.Cleanup) == "function" then
                    item:Cleanup()
                end
            end
        end

        function Janitor.new()
            return setmetatable({
                _tasks = {},
                _named = {},
                _disposed = false,
            }, Janitor)
        end

        function Janitor:Add(item, methodName, key)
            if self._disposed then
                pcall(cleanupItem, item, methodName)
                return item
            end
            if key ~= nil then
                self:Remove(key)
                self._named[key] = { item = item, method = methodName }
            else
                table.insert(self._tasks, { item = item, method = methodName })
            end
            return item
        end

        function Janitor:Connect(rbxSignal, fn, key)
            local conn = rbxSignal:Connect(fn)
            return self:Add(conn, "Disconnect", key)
        end

        function Janitor:BindRenderStep(name, priority, fn)
            RunService:BindToRenderStep(name, priority, fn)
            return self:Add(function()
                pcall(function()
                    RunService:UnbindFromRenderStep(name)
                end)
            end, nil, "RenderStep:" .. name)
        end

        function Janitor:Remove(key)
            local entry = self._named[key]
            if entry then
                self._named[key] = nil
                pcall(cleanupItem, entry.item, entry.method)
            end
        end

        function Janitor:Cleanup()
            for key, entry in pairs(self._named) do
                self._named[key] = nil
                pcall(cleanupItem, entry.item, entry.method)
            end
            for i = #self._tasks, 1, -1 do
                local entry = self._tasks[i]
                self._tasks[i] = nil
                pcall(cleanupItem, entry.item, entry.method)
            end
        end

        function Janitor:Destroy()
            if self._disposed then
                return
            end
            self._disposed = true
            self:Cleanup()
        end

        return Janitor
    end)

    --========================================================================
    -- MODULE: Core/Signal
    --========================================================================
    LouisHub.Define("Core/Signal", function()
        local Signal = {}
        Signal.__index = Signal

        local Connection = {}
        Connection.__index = Connection

        function Connection.new(signal, fn)
            return setmetatable({
                _signal = signal,
                _fn = fn,
                Connected = true,
            }, Connection)
        end

        function Connection:Disconnect()
            if not self.Connected then
                return
            end
            self.Connected = false
            local listeners = self._signal._listeners
            for i = #listeners, 1, -1 do
                if listeners[i] == self then
                    table.remove(listeners, i)
                    break
                end
            end
        end

        function Signal.new()
            return setmetatable({
                _listeners = {},
                _destroyed = false,
            }, Signal)
        end

        function Signal:Connect(fn)
            assert(type(fn) == "function", "[Signal] Connect expects a function")
            if self._destroyed then
                local dummy = Connection.new(self, fn)
                dummy.Connected = false
                return dummy
            end
            local conn = Connection.new(self, fn)
            table.insert(self._listeners, conn)
            return conn
        end

        function Signal:Once(fn)
            local conn
            conn = self:Connect(function(...)
                if conn and conn.Connected then
                    conn:Disconnect()
                end
                fn(...)
            end)
            return conn
        end

        function Signal:Fire(...)
            if self._destroyed or #self._listeners == 0 then
                return
            end
            local snapshot = cloneTable(self._listeners)
            for i = 1, #snapshot do
                local conn = snapshot[i]
                if conn.Connected then
                    task.spawn(conn._fn, ...)
                end
            end
        end

        function Signal:FireSync(...)
            if self._destroyed or #self._listeners == 0 then
                return
            end
            local snapshot = cloneTable(self._listeners)
            for i = 1, #snapshot do
                local conn = snapshot[i]
                if conn.Connected then
                    local ok, err = pcall(conn._fn, ...)
                    if not ok then
                        warn("[LouisHub/Signal] Listener error:", err)
                    end
                end
            end
        end

        function Signal:Destroy()
            if self._destroyed then
                return
            end
            self._destroyed = true
            for i = #self._listeners, 1, -1 do
                self._listeners[i].Connected = false
                self._listeners[i] = nil
            end
        end

        return Signal
    end)

    --========================================================================
    -- MODULE: Core/Scheduler
    --========================================================================
    LouisHub.Define("Core/Scheduler", function(Require)
        local Janitor = Require("Core/Janitor")
        local Scheduler = {}
        Scheduler.__index = Scheduler

        function Scheduler.new(hubName)
            return setmetatable({
                _name = hubName or "LouisHub",
                _janitor = Janitor.new(),
                _heartbeatTasks = {},
                _renderTasks = {},
                _started = false,
                _renderBindingName = (hubName or "LouisHub") .. "_RenderLoop",
                _stats = {
                    LastHeartbeatMs = 0,
                    LastRenderMs = 0,
                },
            }, Scheduler)
        end

        function Scheduler:AddHeartbeat(id, intervalSeconds, callback)
            self._heartbeatTasks[id] = {
                id = id,
                interval = intervalSeconds or 0,
                elapsed = 0,
                callback = callback,
                enabled = true,
            }
            return function()
                self._heartbeatTasks[id] = nil
            end
        end

        function Scheduler:AddRenderStep(id, intervalSeconds, callback)
            self._renderTasks[id] = {
                id = id,
                interval = intervalSeconds or 0,
                elapsed = 0,
                callback = callback,
                enabled = true,
            }
            return function()
                self._renderTasks[id] = nil
            end
        end

        function Scheduler:SetTaskEnabled(id, enabled)
            if self._heartbeatTasks[id] then
                self._heartbeatTasks[id].enabled = enabled == true
            end
            if self._renderTasks[id] then
                self._renderTasks[id].enabled = enabled == true
            end
        end

        function Scheduler:RemoveTask(id)
            self._heartbeatTasks[id] = nil
            self._renderTasks[id] = nil
        end

        function Scheduler:GetStats()
            return self._stats
        end

        function Scheduler:Start()
            if self._started then
                return
            end
            self._started = true

            self._janitor:Connect(RunService.Heartbeat, function(dt)
                local t0 = os.clock()
                for _, entry in pairs(self._heartbeatTasks) do
                    if entry.enabled then
                        if entry.interval <= 0 then
                            local ok, err = pcall(entry.callback, dt)
                            if not ok then
                                warn("[LouisHub/Scheduler] Heartbeat '" .. tostring(entry.id) .. "' error:", err)
                            end
                        else
                            entry.elapsed = entry.elapsed + dt
                            if entry.elapsed >= entry.interval then
                                local stepDt = entry.elapsed
                                entry.elapsed = 0
                                local ok, err = pcall(entry.callback, stepDt)
                                if not ok then
                                    warn("[LouisHub/Scheduler] Heartbeat '" .. tostring(entry.id) .. "' error:", err)
                                end
                            end
                        end
                    end
                end
                self._stats.LastHeartbeatMs = (os.clock() - t0) * 1000
            end, "Heartbeat")

            local priority = Enum.RenderPriority.Camera.Value + 5
            self._janitor:BindRenderStep(self._renderBindingName, priority, function(dt)
                local t0 = os.clock()
                for _, entry in pairs(self._renderTasks) do
                    if entry.enabled then
                        if entry.interval <= 0 then
                            local ok, err = pcall(entry.callback, dt)
                            if not ok then
                                warn("[LouisHub/Scheduler] RenderStep '" .. tostring(entry.id) .. "' error:", err)
                            end
                        else
                            entry.elapsed = entry.elapsed + dt
                            if entry.elapsed >= entry.interval then
                                local stepDt = entry.elapsed
                                entry.elapsed = 0
                                local ok, err = pcall(entry.callback, stepDt)
                                if not ok then
                                    warn("[LouisHub/Scheduler] RenderStep '" .. tostring(entry.id) .. "' error:", err)
                                end
                            end
                        end
                    end
                end
                self._stats.LastRenderMs = (os.clock() - t0) * 1000
            end)
        end

        function Scheduler:Destroy()
            self._started = false
            clearTable(self._heartbeatTasks)
            clearTable(self._renderTasks)
            self._janitor:Destroy()
        end

        return Scheduler
    end)

    --========================================================================
    -- MODULE: Core/HookGuard (Scoped Wrapper + Tagged Patching)
    --========================================================================
    LouisHub.Define("Core/HookGuard", function()
        local HookGuard = {}
        HookGuard.__index = HookGuard

        if type(GlobalEnv._LouisHubOriginalHooks) ~= "table" then
            GlobalEnv._LouisHubOriginalHooks = setmetatable({}, { __mode = "k" })
        end
        local GlobalOriginals = GlobalEnv._LouisHubOriginalHooks

        function HookGuard.new(store)
            return setmetatable({
                _store = store,
                _wrapped = {},
                _disposed = false,
            }, HookGuard)
        end

        function HookGuard:IsBypassEnabled()
            if self._disposed then
                return false
            end
            if self._store then
                return self._store:Get("Meta.BypassMode") == true
            end
            return true
        end

        function HookGuard:IsMonkeyPatchEnabled()
            if self._disposed then
                return false
            end
            if self._store then
                return self._store:Get("Meta.MonkeyPatchMode") == true
            end
            return false
        end

        function HookGuard:GetTrueOriginal(targetTable, methodName)
            if type(targetTable) ~= "table" or type(methodName) ~= "string" then
                return nil
            end
            local modOriginals = GlobalOriginals[targetTable]
            if modOriginals and type(modOriginals[methodName]) == "function" then
                return modOriginals[methodName]
            end
            local cur = targetTable[methodName]
            if type(cur) == "function" then
                return cur
            end
            return nil
        end

        function HookGuard:WrapTagged(tag, targetTable, methodName, wrapperFactory)
            if self._disposed or type(targetTable) ~= "table" or type(methodName) ~= "string" then
                return false
            end
            local currentFn = targetTable[methodName]
            if type(currentFn) ~= "function" then
                return false
            end

            local modOriginals = GlobalOriginals[targetTable]
            if not modOriginals then
                modOriginals = {}
                GlobalOriginals[targetTable] = modOriginals
            end

            local trueOriginal = modOriginals[methodName]
            if type(trueOriginal) ~= "function" then
                trueOriginal = currentFn
                modOriginals[methodName] = trueOriginal
            end

            for _, existing in ipairs(self._wrapped) do
                if existing.tag == tag and existing.target == targetTable and existing.key == methodName then
                    return true
                end
            end

            local wrappedFn = wrapperFactory(trueOriginal, self)
            if type(wrappedFn) ~= "function" then
                return false
            end

            targetTable[methodName] = wrappedFn
            table.insert(self._wrapped, {
                tag = tag or "Scoped",
                target = targetTable,
                key = methodName,
                original = trueOriginal,
                wrapped = wrappedFn,
            })
            return true
        end

        function HookGuard:Wrap(targetTable, methodName, wrapperFactory)
            return self:WrapTagged("Scoped", targetTable, methodName, wrapperFactory)
        end

        function HookGuard:RestoreTag(tag)
            for i = #self._wrapped, 1, -1 do
                local entry = self._wrapped[i]
                if entry.tag == tag then
                    pcall(function()
                        if type(entry.target) == "table" and type(entry.original) == "function" then
                            if entry.target[entry.key] == entry.wrapped then
                                entry.target[entry.key] = entry.original
                            end
                        end
                    end)
                    table.remove(self._wrapped, i)
                end
            end
        end

        function HookGuard:Restore(targetTable, methodName)
            for i = #self._wrapped, 1, -1 do
                local entry = self._wrapped[i]
                if entry.target == targetTable and entry.key == methodName then
                    pcall(function()
                        if entry.target[entry.key] == entry.wrapped then
                            entry.target[entry.key] = entry.original
                        end
                    end)
                    table.remove(self._wrapped, i)
                end
            end
        end

        function HookGuard:RestoreAll()
            for i = #self._wrapped, 1, -1 do
                local entry = self._wrapped[i]
                self._wrapped[i] = nil
                pcall(function()
                    if type(entry.target) == "table" and type(entry.original) == "function" then
                        entry.target[entry.key] = entry.original
                    end
                end)
            end
        end

        function HookGuard:GetWrappedCount(tag)
            if not tag then
                return #self._wrapped
            end
            local count = 0
            for _, entry in ipairs(self._wrapped) do
                if entry.tag == tag then
                    count = count + 1
                end
            end
            return count
        end

        function HookGuard:Destroy()
            if self._disposed then
                return
            end
            self._disposed = true
            self:RestoreAll()
        end

        return HookGuard
    end)

    --========================================================================
    -- MODULE: Core/Locale (Clean Unified EN/ID Dictionary + Formatting)
    --========================================================================
    LouisHub.Define("Core/Locale", function()
        local Locale = {}

        local STRINGS = {
            EN = {
                -- Tabs
                TAB_STRIKER = "STRIKER",
                TAB_GK = "GOALKEEPER",
                TAB_VISUALS = "RADAR & 3D",
                TAB_CONFIG = "CONFIG",

                -- Striker Sections
                SEC_SHOOT = "Auto Shoot & Anti-GK Targeting",
                SEC_VOLLEY = "Auto Volley, Bicycle & Headbutt",
                SEC_DRIBBLE = "Dmc Predictive Dribble, Pass & Stamina",

                -- Striker Controls
                LBL_AUTOSHOOT = "Auto Shoot (When Carrying)",
                SUB_AUTOSHOOT = "Automatically shoots toward the safest Anti-GK corner",
                LBL_SHOTMODE = "Shot Mode",
                LBL_PLACEMENT = "Goal Placement",
                LBL_ANTIGK_GATE = "Anti-GK Reach Gate",
                SUB_ANTIGK_GATE = "Holds long shots if enemy GK covers every corner",
                LBL_ANTIGK_MARGIN = "Anti-GK Safe Margin",
                LBL_LOCK_AIM = "Lock Aim (Fallback Mode)",
                SUB_LOCK_AIM = "Locks camera during charge when Bypass Mode is OFF",
                LBL_RANGE_MODE = "Range Mode",
                LBL_MIN_SHOOT = "Min Shoot Distance",
                LBL_MAX_SHOOT = "Max Shoot Distance",
                LBL_QUICKSNAP = "Quick Snap Distance",
                LBL_POWER_MODE = "Power Mode",
                LBL_MANUAL_POWER = "Manual Power %",
                LBL_AUTO_CURVE = "Auto Curve Bypass",
                SUB_AUTO_CURVE = "Applies optimal curve to bend around defenders/GK",
                LBL_ANTI_BLOCK = "Anti-Block Shot Gate",
                SUB_ANTI_BLOCK = "Holds shot if a defender blocks the ball path",

                LBL_AUTO_VOLLEY = "Auto Volley Shoot",
                SUB_AUTO_VOLLEY = "Automatically strikes incoming passes/flicks to open corners",
                LBL_VOLLEY_PLACE = "Volley Placement",
                LBL_VOLLEY_DIST = "Volley Max Distance",
                LBL_ALLOW_BICYCLE = "Allow Bicycle Shot",
                LBL_AUTO_JUMP_BIKE = "Auto Jump for Bicycle",
                SUB_AUTO_JUMP_BIKE = "Automatically jumps when a high ball arrives",
                LBL_ALLOW_HEADBUTT = "Allow Headbutt",

                LBL_AUTO_DRIBBLE = "Auto Dribble (Dmc Engine)",
                SUB_AUTO_DRIBBLE = "Predicts enemy slides & kick charges with ping/pose alignment",
                LBL_PASS_RADAR = "Pass Lane Radar",
                SUB_PASS_RADAR = "Highlights teammate with the cleanest pass lane",
                LBL_CURVE_GUIDE = "Curve & Endpoint Guide",
                LBL_STAMINA_GUARD = "Stamina Guard (Anti-Exhaust)",
                SUB_STAMINA_GUARD = "Cuts sprint before 0% to prevent 100% recovery lock",
                LBL_STAMINA_FLOOR = "Stop Sprint At %",
                LBL_TACKLE_RING = "Tackle Reach Ring (Off-Ball)",

                -- Goalkeeper Sections & Controls (Dmc Full Suite + Louis HUD)
                SEC_GK_SAVE = "Goalkeeper Automation (Dmc Engine)",
                SEC_GK_POS = "Goalkeeper Positioning & Coverage",
                SEC_GK_DIST = "Threat HUD & Distribution",

                LBL_AUTO_DIVE = "Auto Save (Dmc Planner)",
                SUB_AUTO_DIVE = "3D swept contact solver with receiver-timing wait",
                LBL_CLOSE_RUSH = "Close-Range Rush",
                SUB_CLOSE_RUSH = "Rushes enemy carriers inside the box when intercept is verified",
                LBL_HIGH_JUMPS = "High-Ball Jumps",
                SUB_HIGH_JUMPS = "Jumps to intercept lofted shots before crossing the line",
                LBL_JUMP_THEN_DIVE = "Jump Then Dive",
                SUB_JUMP_THEN_DIVE = "Allows automatic follow-up dive after an air jump",
                LBL_DIVE_DIRECTION = "Dive Direction Filter",
                LBL_BACK_RECOVERY = "Lob / Back Recovery",
                SUB_BACK_RECOVERY = "Includes backward/diagonal recovery dives on high/late balls",

                LBL_POS_ASSIST = "Position Assist",
                SUB_POS_ASSIST = "Automatically positions keeper along threat lines",
                LBL_PRESHOT_COVERAGE = "Pre-Shot Angle Coverage",
                SUB_PRESHOT_COVERAGE = "Bisects goal angle while enemy carrier holds the ball",
                LBL_POS_MODE = "Position Mode",
                LBL_RESPECT_MANUAL = "Manual Movement First",
                SUB_RESPECT_MANUAL = "Yields immediately when WASD / thumbstick input is active",

                LBL_PRESHOT_ALERT = "Pre-Shot Threat Alert",
                SUB_PRESHOT_ALERT = "Predicts shot trajectory while enemy striker is charging",
                LBL_DIVE_ADVISOR = "Dive Advisor HUD Banner",
                SUB_DIVE_ADVISOR = "Shows inbound ETA, recommended direction & lock status",
                LBL_CLEAR_GUARD = "Clear Guard & Safe Pass",
                SUB_CLEAR_GUARD = "Monitors forced-clear timer & open teammates",
                LBL_GK_BADGE = "GK Zone Badge",
                BTN_SMART_DIVE = "Trigger Smart Dive Now",

                -- Radar & 3D
                SEC_RADAR2D = "2D Tactical Pitch Radar",
                SEC_TRAJ3D = "3D World Trajectory",
                SEC_HUD_LAYOUT = "HUD Layout & Persistent Controls",

                LBL_ENABLE_RADAR = "Enable 2D Radar",
                LBL_RADAR_SIZE = "Radar Size",
                LBL_RADAR_OPACITY = "Radar Opacity",
                LBL_TRAJ_3D = "3D Ball Trajectory Arc",
                LBL_MAX_BOUNCE = "Max Bounce Preview",
                LBL_REBOUND_MARKER = "Rebound Drop Marker",
                LBL_GOAL_MARKER = "Goal Target 3D Marker",
                LBL_DEBUG_OVERLAYS = "Show Dive Vector & Save Debug",

                LBL_SHOW_FLOAT = "Show Floating LOUIS Pill",
                SUB_SHOW_FLOAT = "Persistent pill to open/close menu anytime",
                LBL_SHOW_QUICKBAR = "Show Quick Action Bar",
                LBL_SHOW_TELEMETRY = "Show Top Telemetry Pill",
                LBL_LOCK_HUD = "Lock HUD Dragging",
                LBL_DASH_SCALE = "Dashboard Scale",
                LBL_DASH_OPACITY = "Dashboard Opacity",

                -- Config & Session
                SEC_TELEMETRY = "Live Telemetry",
                SEC_LANGUAGE = "Language",
                SEC_ENGINE = "Execution & Override Engine",
                SEC_CONFIG_IO = "Config Save / Load (JSON)",
                SEC_KEYBINDS = "Keybinds",
                SEC_SESSION = "Session",

                LBL_LANGUAGE = "Language / Bahasa",
                LBL_BYPASS_MODE = "Bypass Mode (Scoped Wrap)",
                SUB_BYPASS_MODE = "Default ON: Safe, temporary wrapper active only during auto-actions",
                WARN_MONKEY_TITLE = "HIGH RISK WARNING",
                WARN_MONKEY_BODY = "True Monkey Patch globally overwrites live game module functions (Reticle, AimAssist, Shoot, Spin, Dive, Dodge). High risk of anti-exploit flags, server kicks/bans, or physics desync.",
                LBL_MONKEY_PATCH = "True Monkey Patch Mode [HIGH RISK]",
                SUB_MONKEY_PATCH = "Default OFF: Globally patches live modules even for manual actions",

                LBL_PROFILE_PH = "Profile Name (e.g. Default)",
                BTN_LIST_PROFILES = "PROFILES",
                LBL_SAVED_PREFIX = "Saved:",
                BTN_SAVE_CFG = "Save Config",
                BTN_LOAD_CFG = "Load Config",
                BTN_DEL_PROFILE = "Delete Profile",
                BTN_RESET_DEF = "Reset Default Settings",
                LBL_AUTOSAVE = "Auto-Save Config",
                LBL_AUTOLOAD = "Auto-Load on Startup",
                LBL_KEY_MENU = "Toggle Louis Hub Menu",
                LBL_KEY_FLICK = "Striker Flick Combo",
                LBL_KEY_GKDIVE = "Goalkeeper Smart Dive",
                BTN_UNLOAD = "UNLOAD LOUIS HUB",
                PRESS_KEY = "Press Key...",

                -- Quick Bar & Radar
                Q_SHOOT = "SHOOT",
                Q_VOLLEY = "VOLLEY",
                Q_DRIBBLE = "DRIBBLE",
                Q_FLICK = "FLICK",
                Q_STAMINA = "STAMINA",
                Q_AUTODIVE = "AUTO SAVE",
                Q_SMARTDIVE = "SMART DIVE",
                Q_RUSH = "RUSH",
                Q_COVER = "COVER",
                Q_POS = "POS ASSIST",
                RADAR_TITLE = "LOUIS HUB RADAR",

                -- Toasts
                TOAST_LOADED_BOOT = "v%s ready (%s) | Bypass: %s",
                TOAST_BYPASS_ON = "Bypass Mode: Scoped Wrap ON",
                TOAST_BYPASS_OFF = "Bypass Mode: Safe Fallback OFF",
                TOAST_MONKEY_ON = "HIGH RISK: True Monkey Patch ENABLED!",
                TOAST_MONKEY_OFF = "True Monkey Patch DISABLED (Originals Restored)",
                TOAST_SAVED = "Saved profile: %s",
                TOAST_SAVED_MEM = "Saved in memory: %s",
                TOAST_LOADED = "Loaded profile: %s",
                TOAST_LOAD_FAIL = "Load failed: %s",
                TOAST_DELETED = "Profile deleted",
                TOAST_RESET = "Config reset to defaults",
            },
            ID = {
                -- Tabs
                TAB_STRIKER = "STRIKER",
                TAB_GK = "KIPER",
                TAB_VISUALS = "RADAR & 3D",
                TAB_CONFIG = "CONFIG",

                -- Striker Sections
                SEC_SHOOT = "Auto Shoot & Target Anti-Kiper",
                SEC_VOLLEY = "Auto Volley, Salto & Sundulan",
                SEC_DRIBBLE = "Dribble Prediktif Dmc, Umpan & Stamina",

                -- Striker Controls
                LBL_AUTOSHOOT = "Auto Shoot (Saat Bawa Bola)",
                SUB_AUTOSHOOT = "Otomatis tembak ke sudut teraman dari kiper",
                LBL_SHOTMODE = "Mode Tembakan",
                LBL_PLACEMENT = "Penempatan Gol",
                LBL_ANTIGK_GATE = "Filter Jangkauan Kiper",
                SUB_ANTIGK_GATE = "Tahan tembakan jauh jika kiper menutup semua sudut",
                LBL_ANTIGK_MARGIN = "Margin Aman Anti-Kiper",
                LBL_LOCK_AIM = "Kunci Kamera (Mode Fallback)",
                SUB_LOCK_AIM = "Kunci kamera saat charge jika Bypass Mode mati",
                LBL_RANGE_MODE = "Mode Jarak",
                LBL_MIN_SHOOT = "Jarak Tembak Min",
                LBL_MAX_SHOOT = "Jarak Tembak Maks",
                LBL_QUICKSNAP = "Jarak Quick Snap",
                LBL_POWER_MODE = "Mode Kekuatan",
                LBL_MANUAL_POWER = "Kekuatan Manual %",
                LBL_AUTO_CURVE = "Auto Curve Bypass",
                SUB_AUTO_CURVE = "Tendangan melengkung otomatis melewati bek/kiper",
                LBL_ANTI_BLOCK = "Filter Anti-Blok Bek",
                SUB_ANTI_BLOCK = "Tahan tembakan jika bek tepat menghalangi jalur bola",

                LBL_AUTO_VOLLEY = "Auto Volley Shoot",
                SUB_AUTO_VOLLEY = "Otomatis sambut umpan / flick ke sudut kosong",
                LBL_VOLLEY_PLACE = "Penempatan Volley",
                LBL_VOLLEY_DIST = "Jarak Maks Volley",
                LBL_ALLOW_BICYCLE = "Izinkan Salto (Bicycle)",
                LBL_AUTO_JUMP_BIKE = "Lompat Otomatis untuk Salto",
                SUB_AUTO_JUMP_BIKE = "Otomatis lompat saat bola tinggi datang",
                LBL_ALLOW_HEADBUTT = "Izinkan Sundulan (Headbutt)",

                LBL_AUTO_DRIBBLE = "Auto Dribble (Engine Dmc)",
                SUB_AUTO_DRIBBLE = "Prediksi slide & charge tendangan lawan dengan sinkronisasi ping",
                LBL_PASS_RADAR = "Radar Jalur Umpan",
                SUB_PASS_RADAR = "Sorot rekan setim dengan jalur umpan terbersih",
                LBL_CURVE_GUIDE = "Garis Panduan Curve & Tujuan",
                LBL_STAMINA_GUARD = "Penjaga Stamina (Anti-Habis)",
                SUB_STAMINA_GUARD = "Putus sprint sebelum 0% agar tidak terkunci ke 100%",
                LBL_STAMINA_FLOOR = "Hentikan Sprint Di %",
                LBL_TACKLE_RING = "Cincin Jangkauan Tackle (Off-Ball)",

                -- Goalkeeper Sections & Controls
                SEC_GK_SAVE = "Otomasi Kiper (Engine Dmc)",
                SEC_GK_POS = "Posisi Kiper & Penutupan Sudut",
                SEC_GK_DIST = "HUD Ancaman & Distribusi",

                LBL_AUTO_DIVE = "Auto Save (Planner Dmc)",
                SUB_AUTO_DIVE = "Validasi kontak 3D penuh dengan jeda waktu penerima",
                LBL_CLOSE_RUSH = "Rush Jarak Dekat",
                SUB_CLOSE_RUSH = "Maju sergap pembawa bola di kotak penalti saat terverifikasi",
                LBL_HIGH_JUMPS = "Lompat Bola Tinggi",
                SUB_HIGH_JUMPS = "Lompat otomatis untuk menepis bola lambung",
                LBL_JUMP_THEN_DIVE = "Lompat Lalu Dive",
                SUB_JUMP_THEN_DIVE = "Izinkan dive lanjutan otomatis setelah lompatan udara",
                LBL_DIVE_DIRECTION = "Filter Arah Dive",
                LBL_BACK_RECOVERY = "Pemulihan Lob / Belakang",
                SUB_BACK_RECOVERY = "Aktifkan dive mundur/diagonal untuk bola tinggi atau telat",

                LBL_POS_ASSIST = "Bantuan Posisi",
                SUB_POS_ASSIST = "Otomatis posisikan kiper mengikuti garis ancaman",
                LBL_PRESHOT_COVERAGE = "Tutup Sudut Pra-Tembakan",
                SUB_PRESHOT_COVERAGE = "Membagi sudut tembak saat lawan masih membawa bola",
                LBL_POS_MODE = "Mode Posisi",
                LBL_RESPECT_MANUAL = "Prioritas Gerak Manual",
                SUB_RESPECT_MANUAL = "Berhenti otomatis saat tombol WASD / analog digerakkan",

                LBL_PRESHOT_ALERT = "Peringatan Pra-Tembakan",
                SUB_PRESHOT_ALERT = "Prediksi arah & curve saat striker lawan charging",
                LBL_DIVE_ADVISOR = "Banner Penasihat Dive",
                SUB_DIVE_ADVISOR = "Tampilkan ETA bola, arah terbaik & status assist",
                LBL_CLEAR_GUARD = "Penjaga Clear & Umpan Aman",
                SUB_CLEAR_GUARD = "Pantau timer forced-clear & rekan yang bebas",
                LBL_GK_BADGE = "Lencana Zona Kiper",
                BTN_SMART_DIVE = "Picu Smart Dive Sekarang",

                -- Radar & 3D
                SEC_RADAR2D = "Radar Lapangan Taktis 2D",
                SEC_TRAJ3D = "Lintasan Bola 3D",
                SEC_HUD_LAYOUT = "Tata Letak HUD & Kontrol Permanen",

                LBL_ENABLE_RADAR = "Aktifkan Radar 2D",
                LBL_RADAR_SIZE = "Ukuran Radar",
                LBL_RADAR_OPACITY = "Transparansi Radar",
                LBL_TRAJ_3D = "Garis Lintasan Bola 3D",
                LBL_MAX_BOUNCE = "Maks Pantulan Preview",
                LBL_REBOUND_MARKER = "Penanda Titik Jatuh Bola",
                LBL_GOAL_MARKER = "Penanda 3D Target Gol",
                LBL_DEBUG_OVERLAYS = "Tampilkan Vektor Dive & Debug",

                LBL_SHOW_FLOAT = "Tampilkan Tombol Apung LOUIS",
                SUB_SHOW_FLOAT = "Tombol permanen untuk buka/tutup menu kapan saja",
                LBL_SHOW_QUICKBAR = "Tampilkan Quick Action Bar",
                LBL_SHOW_TELEMETRY = "Tampilkan Strip Telemetri Atas",
                LBL_LOCK_HUD = "Kunci Geser HUD",
                LBL_DASH_SCALE = "Skala Dashboard",
                LBL_DASH_OPACITY = "Transparansi Dashboard",

                -- Config & Session
                SEC_TELEMETRY = "Telemetri Langsung",
                SEC_LANGUAGE = "Bahasa",
                SEC_ENGINE = "Engine Eksekusi & Override",
                SEC_CONFIG_IO = "Simpan / Muat Config (JSON)",
                SEC_KEYBINDS = "Tombol Pintas (Keybinds)",
                SEC_SESSION = "Sesi",

                LBL_LANGUAGE = "Bahasa / Language",
                LBL_BYPASS_MODE = "Bypass Mode (Scoped Wrap)",
                SUB_BYPASS_MODE = "Default ON: Wrapper aman & sementara hanya saat auto-action",
                WARN_MONKEY_TITLE = "PERINGATAN RISIKO TINGGI",
                WARN_MONKEY_BODY = "True Monkey Patch menimpa fungsi modul game secara global (Reticle, AimAssist, Shoot, Spin, Dive, Dodge). Risiko tinggi terkena flag anti-exploit, kick/ban server, atau desync fisika.",
                LBL_MONKEY_PATCH = "True Monkey Patch [RISIKO TINGGI]",
                SUB_MONKEY_PATCH = "Default OFF: Patch global modul live termasuk aksi manual",

                LBL_PROFILE_PH = "Nama Profil (cth. Default)",
                BTN_LIST_PROFILES = "PROFIL",
                LBL_SAVED_PREFIX = "Tersimpan:",
                BTN_SAVE_CFG = "Simpan Config",
                BTN_LOAD_CFG = "Muat Config",
                BTN_DEL_PROFILE = "Hapus Profil",
                BTN_RESET_DEF = "Reset ke Default",
                LBL_AUTOSAVE = "Simpan Otomatis Config",
                LBL_AUTOLOAD = "Muat Otomatis Saat Mulai",
                LBL_KEY_MENU = "Buka/Tutup Menu Louis Hub",
                LBL_KEY_FLICK = "Kombo Flick Striker",
                LBL_KEY_GKDIVE = "Smart Dive Kiper",
                BTN_UNLOAD = "MATIKAN LOUIS HUB",
                PRESS_KEY = "Tekan Tombol...",

                -- Quick Bar & Radar
                Q_SHOOT = "TEMBAK",
                Q_VOLLEY = "VOLLEY",
                Q_DRIBBLE = "DRIBBLE",
                Q_FLICK = "FLICK",
                Q_STAMINA = "STAMINA",
                Q_AUTODIVE = "AUTO SAVE",
                Q_SMARTDIVE = "DIVE PINTAR",
                Q_RUSH = "RUSH",
                Q_COVER = "TUTUP",
                Q_POS = "POSISI",
                RADAR_TITLE = "RADAR LOUIS HUB",

                -- Toasts
                TOAST_LOADED_BOOT = "v%s siap (%s) | Bypass: %s",
                TOAST_BYPASS_ON = "Bypass Mode: Scoped Wrap AKTIF",
                TOAST_BYPASS_OFF = "Bypass Mode: Fallback Aman MATI",
                TOAST_MONKEY_ON = "RISIKO TINGGI: True Monkey Patch AKTIF!",
                TOAST_MONKEY_OFF = "True Monkey Patch MATI (Fungsi Asli Dipulihkan)",
                TOAST_SAVED = "Profil tersimpan: %s",
                TOAST_SAVED_MEM = "Tersimpan di memori: %s",
                TOAST_LOADED = "Profil dimuat: %s",
                TOAST_LOAD_FAIL = "Gagal memuat: %s",
                TOAST_DELETED = "Profil dihapus",
                TOAST_RESET = "Config dikembalikan ke default",
            },
        }

        local LocaleController = {}
        LocaleController.__index = LocaleController

        function LocaleController.new(store)
            return setmetatable({
                _store = store,
            }, LocaleController)
        end

        function LocaleController:GetLang()
            local lang = self._store and self._store:Get("Meta.Language") or "EN"
            if lang ~= "EN" and lang ~= "ID" then
                return "EN"
            end
            return lang
        end

        function LocaleController:T(key, ...)
            local lang = self:GetLang()
            local dict = STRINGS[lang] or STRINGS.EN
            local template = dict[key] or STRINGS.EN[key] or tostring(key)
            if select("#", ...) > 0 then
                local ok, formatted = pcall(string.format, template, ...)
                if ok then
                    return formatted
                end
            end
            return template
        end

        return LocaleController
    end)

    --========================================================================
    -- MODULE: Core/Store (Reactive State + Executor JSON Config Save/Load)
    --========================================================================
    LouisHub.Define("Core/Store", function(Require)
        local Signal = Require("Core/Signal")

        local BASE_FOLDER = "LouisHub"
        local GAME_FOLDER = "LouisHub/IllegalSoccer"
        local META_FILE = GAME_FOLDER .. "/_meta.json"

        local DEFAULT_CONFIG = {
            Meta = {
                ActiveProfile = "Default",
                AutoSave = true,
                AutoLoad = true,
                Language = "EN",
                BypassMode = true,
                MonkeyPatchMode = false,
            },
            UI = {
                DashboardOpen = true,
                DashboardMinimized = false,
                HudLocked = false,
                HudScale = 1.0,
                HudOpacity = 0.94,
                ShowQuickBar = true,
                ShowTelemetryStrip = true,
                ShowFloatingButton = true,
                ToggleKey = "RightShift",
                FloatBtnPos = { XS = 0, XO = 16, YS = 0.14, YO = 0 },
                TelemetryPos = { XS = 0.5, XO = 0, YS = 0, YO = 8 },
                QuickBarPos = { XS = 0.5, XO = 0, YS = 1, YO = -16 },
                RadarPos = { XS = 0, XO = 14, YS = 0.5, YO = -105 },
            },
            Striker = {
                AutoShoot = false,
                ShotMode = "SmartAuto",
                RangeMode = "Smart",
                MinShootDistance = 16,
                MaxShootDistance = 68,
                HardCapDistance = 100,
                QuickSnapDistance = 16,
                ShotPlacement = "AntiGK",
                PowerMode = "Adaptive",
                ManualPowerPercent = 96,
                AutoCurveBypass = true,
                AntiBlockGate = true,
                AntiGKReachCheck = true,
                AntiGKMinMarginStuds = 5.5,
                LockAimDuringShot = true,

                AutoVolley = false,
                VolleyMaxDistance = 85,
                AllowBicycleShot = true,
                AutoJumpForBicycle = true,
                AllowHeadbutt = true,
                VolleyPlacement = "AntiGK",

                FlickComboKey = "F",
                AutoDribble = false,
                PassLaneRadar = true,
                CurveGuide = true,
                StaminaGuard = true,
                StaminaFloorPercent = 10,
                TackleReachRing = true,
            },
            Goalkeeper = {
                -- Dmc Goalkeeper Engine Settings
                AutoDive = false,
                CloseRangeRush = true,
                HighBallJumps = true,
                JumpThenDive = true,
                DiveFilter = "SMART", -- "SMART" | "FORWARD" | "LEFT" | "RIGHT" | "SIDES"
                BackwardRecovery = true,
                PositionAssist = true,
                PreShotCoverage = true,
                PositionMode = "THREATS", -- "THREATS" | "HOME_AND_THREATS"
                RespectManualMovement = true,

                -- Louis Hub Advisor & Distribution Settings
                PreShotThreatAlert = true,
                DiveAdvisor = true,
                SmartDiveKey = "E",
                ClearGuard = true,
                GKZoneBadge = true,
            },
            Visuals = {
                Radar2DEnabled = true,
                RadarSize = 156,
                RadarOpacity = 0.85,
                Trajectory3DEnabled = true,
                TrajectoryMaxBounces = 2,
                ShowReboundMarker = true,
                ShowGoalTargetMarker = true,
                ShowDebugOverlays = true,
                AccentColor = { R = 64, G = 196, B = 255 },
            },
        }

        local function hasFileApi()
            return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
        end

        local function ensureDirectories()
            if type(makefolder) ~= "function" or type(isfolder) ~= "function" then
                return
            end
            pcall(function()
                if not isfolder(BASE_FOLDER) then
                    makefolder(BASE_FOLDER)
                end
                if not isfolder(GAME_FOLDER) then
                    makefolder(GAME_FOLDER)
                end
            end)
        end

        local function sanitizeProfileName(name)
            local str = tostring(name or "Default")
            str = str:gsub("[^%w_%-%s]", ""):gsub("^%s+", ""):gsub("%s+$", "")
            if str == "" then
                str = "Default"
            end
            return str
        end

        local function mergeDefaults(defaults, loaded)
            if type(loaded) ~= "table" then
                return deepCopy(defaults)
            end
            local result = {}
            for k, defVal in pairs(defaults) do
                local loadedVal = loaded[k]
                if type(defVal) == "table" then
                    result[k] = mergeDefaults(defVal, loadedVal)
                elseif loadedVal ~= nil and type(loadedVal) == type(defVal) then
                    result[k] = loadedVal
                else
                    result[k] = defVal
                end
            end
            return result
        end

        local function splitPath(path)
            local parts = {}
            for segment in string.gmatch(path, "[^%.]+") do
                table.insert(parts, segment)
            end
            return parts
        end

        local Store = {}
        Store.__index = Store

        function Store.new()
            local self = setmetatable({
                _config = deepCopy(DEFAULT_CONFIG),
                _memoryProfiles = {},
                _changedSignal = Signal.new(),
                _pathSignals = {},
                _saveScheduled = false,
                _fileSupported = hasFileApi(),
            }, Store)

            if self._fileSupported then
                ensureDirectories()
                local meta = self:_readJsonFile(META_FILE)
                if type(meta) == "table" and type(meta.LastProfile) == "string" then
                    self._config.Meta.ActiveProfile = sanitizeProfileName(meta.LastProfile)
                end
                if self._config.Meta.AutoLoad then
                    self:LoadConfig(self._config.Meta.ActiveProfile, true)
                end
            end

            self._config.UI.DashboardOpen = true
            return self
        end

        function Store:IsFilePersistenceAvailable()
            return self._fileSupported
        end

        function Store:_readJsonFile(filePath)
            if not self._fileSupported or not HttpService then
                return nil
            end
            local okExists, exists = pcall(isfile, filePath)
            if not okExists or not exists then
                return nil
            end
            local okRead, content = pcall(readfile, filePath)
            if not okRead or type(content) ~= "string" or content == "" then
                return nil
            end
            local okDecode, decoded = pcall(function()
                return HttpService:JSONDecode(content)
            end)
            if okDecode and type(decoded) == "table" then
                return decoded
            end
            return nil
        end

        function Store:_writeJsonFile(filePath, dataTable)
            if not self._fileSupported or not HttpService then
                return false
            end
            ensureDirectories()
            local okEncode, json = pcall(function()
                return HttpService:JSONEncode(dataTable)
            end)
            if not okEncode or type(json) ~= "string" then
                return false
            end
            local okWrite = pcall(writefile, filePath, json)
            return okWrite == true
        end

        function Store:GetProfilePath(profileName)
            return GAME_FOLDER .. "/" .. sanitizeProfileName(profileName) .. ".json"
        end

        function Store:GetDefaultConfig()
            return deepCopy(DEFAULT_CONFIG)
        end

        function Store:GetAll()
            return self._config
        end

        function Store:Get(path)
            local parts = splitPath(path)
            local cur = self._config
            for i = 1, #parts do
                if type(cur) ~= "table" then
                    return nil
                end
                cur = cur[parts[i]]
            end
            return cur
        end

        function Store:_scheduleAutoSave()
            if not self._config.Meta.AutoSave or self._saveScheduled then
                return
            end
            self._saveScheduled = true
            task.delay(0.4, function()
                self._saveScheduled = false
                self:SaveConfig(self._config.Meta.ActiveProfile)
            end)
        end

        function Store:Set(path, value, silent)
            local parts = splitPath(path)
            if #parts == 0 then
                return false
            end
            local cur = self._config
            for i = 1, #parts - 1 do
                local key = parts[i]
                if type(cur[key]) ~= "table" then
                    cur[key] = {}
                end
                cur = cur[key]
            end
            local leaf = parts[#parts]
            local oldValue = cur[leaf]
            if oldValue == value then
                return false
            end
            cur[leaf] = value

            if not silent then
                self._changedSignal:Fire(path, value, oldValue)
                local pathSig = self._pathSignals[path]
                if pathSig then
                    pathSig:Fire(value, oldValue, path)
                end
            end

            if path ~= "UI.DashboardOpen" and path ~= "UI.DashboardMinimized" then
                self:_scheduleAutoSave()
            end
            return true
        end

        function Store:OnChanged(path, callback)
            if type(path) == "function" then
                return self._changedSignal:Connect(path)
            end
            local sig = self._pathSignals[path]
            if not sig then
                sig = Signal.new()
                self._pathSignals[path] = sig
            end
            return sig:Connect(callback)
        end

        function Store:SaveConfig(profileName)
            local safeName = sanitizeProfileName(profileName or self._config.Meta.ActiveProfile)
            self._config.Meta.ActiveProfile = safeName
            local snapshot = deepCopy(self._config)
            self._memoryProfiles[safeName] = snapshot

            if self._fileSupported then
                local savedMain = self:_writeJsonFile(self:GetProfilePath(safeName), snapshot)
                self:_writeJsonFile(META_FILE, { LastProfile = safeName })
                return savedMain, safeName
            end
            return true, safeName
        end

        function Store:LoadConfig(profileName, silentMissing)
            local safeName = sanitizeProfileName(profileName or self._config.Meta.ActiveProfile)
            local loaded = nil
            if self._fileSupported then
                loaded = self:_readJsonFile(self:GetProfilePath(safeName))
            end
            if not loaded then
                loaded = self._memoryProfiles[safeName]
            end
            if not loaded then
                if not silentMissing then
                    return false, "Profile not found: " .. safeName
                end
                return false, "Not found"
            end

            local merged = mergeDefaults(DEFAULT_CONFIG, loaded)
            merged.Meta.ActiveProfile = safeName
            self._config = merged
            self._memoryProfiles[safeName] = deepCopy(merged)

            if self._fileSupported then
                self:_writeJsonFile(META_FILE, { LastProfile = safeName })
            end

            self._changedSignal:Fire("*", merged, nil)
            for path, sig in pairs(self._pathSignals) do
                sig:Fire(self:Get(path), nil, path)
            end
            return true, safeName
        end

        function Store:ListProfiles()
            local found = { Default = true }
            for name in pairs(self._memoryProfiles) do
                found[name] = true
            end
            if self._fileSupported and type(listfiles) == "function" then
                ensureDirectories()
                local ok, files = pcall(listfiles, GAME_FOLDER)
                if ok and type(files) == "table" then
                    for _, filePath in ipairs(files) do
                        local fileName = tostring(filePath):match("([^/\\]+)%.json$")
                        if fileName and fileName ~= "_meta" then
                            found[fileName] = true
                        end
                    end
                end
            end
            local list = {}
            for name in pairs(found) do
                table.insert(list, name)
            end
            table.sort(list)
            return list
        end

        function Store:DeleteProfile(profileName)
            local safeName = sanitizeProfileName(profileName)
            if safeName == "Default" then
                return false, "Cannot delete Default profile"
            end
            self._memoryProfiles[safeName] = nil
            if self._fileSupported and type(delfile) == "function" then
                local filePath = self:GetProfilePath(safeName)
                local okExists, exists = pcall(isfile, filePath)
                if okExists and exists then
                    pcall(delfile, filePath)
                end
            end
            if self._config.Meta.ActiveProfile == safeName then
                self._config.Meta.ActiveProfile = "Default"
                self:SaveConfig("Default")
            end
            return true
        end

        function Store:ResetToDefaults()
            local activeProfile = self._config.Meta.ActiveProfile or "Default"
            local keepLang = self._config.Meta.Language or "EN"
            self._config = deepCopy(DEFAULT_CONFIG)
            self._config.Meta.ActiveProfile = activeProfile
            self._config.Meta.Language = keepLang
            self._changedSignal:Fire("*", self._config, nil)
            for path, sig in pairs(self._pathSignals) do
                sig:Fire(self:Get(path), nil, path)
            end
            self:SaveConfig(activeProfile)
        end

        function Store:Destroy()
            self._changedSignal:Destroy()
            for _, sig in pairs(self._pathSignals) do
                sig:Destroy()
            end
            clearTable(self._pathSignals)
        end

        return Store
    end)

    --========================================================================
    -- MODULE: Bridge/GameModules (Safe Read-Only Lazy Resolver)
    --========================================================================
    LouisHub.Define("Bridge/GameModules", function()
        local GameModules = {}
        local cache = {}
        local failedAt = {}

        local function findByPath(root, dottedPath)
            local cur = root
            for segment in string.gmatch(dottedPath, "[^%.]+") do
                if not cur then
                    return nil
                end
                cur = cur:FindFirstChild(segment)
            end
            return cur
        end

        function GameModules.Get(dottedPath, forceRetry)
            if cache[dottedPath] ~= nil then
                return cache[dottedPath]
            end
            local now = os.clock()
            if not forceRetry and failedAt[dottedPath] and (now - failedAt[dottedPath] < 1.5) then
                return nil
            end
            if not ReplicatedStorage then
                return nil
            end
            local inst = findByPath(ReplicatedStorage, dottedPath)
            if not inst or not inst:IsA("ModuleScript") then
                failedAt[dottedPath] = now
                return nil
            end
            local ok, result = pcall(require, inst)
            if ok and result ~= nil then
                cache[dottedPath] = result
                failedAt[dottedPath] = nil
                return result
            end
            failedAt[dottedPath] = now
            return nil
        end

        function GameModules.GetRemote(groupName, remoteName)
            local remotesMod = GameModules.Get("Modules.Remotes")
            if remotesMod and type(remotesMod.Get) == "function" then
                local ok, remote = pcall(remotesMod.Get, groupName, remoteName)
                if ok and remote then
                    return remote
                end
            end
            if ReplicatedStorage then
                local remFolder = ReplicatedStorage:FindFirstChild("Remotes")
                local grp = remFolder and remFolder:FindFirstChild(groupName)
                local rem = grp and grp:FindFirstChild(remoteName)
                if rem then
                    return rem
                end
            end
            return nil
        end

        function GameModules.GetRemoteGroup(groupName)
            local remotesMod = GameModules.Get("Modules.Remotes")
            if remotesMod and type(remotesMod.GetGroup) == "function" then
                local ok, group = pcall(remotesMod.GetGroup, groupName)
                if ok and type(group) == "table" then
                    return group
                end
            end
            return nil
        end

        function GameModules.GetBallCommandRemotes()
            local list = {}
            if not ReplicatedStorage then
                return list
            end
            local remFolder = ReplicatedStorage:FindFirstChild("Remotes")
            local ballRemotes = remFolder and remFolder:FindFirstChild("Ball")
            if not ballRemotes then
                return list
            end
            for _, child in ipairs(ballRemotes:GetChildren()) do
                if child.Name ~= "State" and (child:IsA("RemoteEvent") or child:IsA("UnreliableRemoteEvent")) then
                    table.insert(list, child)
                end
            end
            return list
        end

        function GameModules.ClearCache()
            clearTable(cache)
            clearTable(failedAt)
        end

        GameModules.Paths = {
            ActionChargeState = "Modules.Actions.ActionChargeState",
            ActionCommands = "Modules.Actions.ActionCommands",
            ActionLocks = "Modules.Actions.ActionLocks",
            ActionMotion = "Modules.Actions.ActionMotion",
            ActionMovement = "Modules.Actions.ActionMovement",
            ActionRemoteProtocol = "Modules.Actions.ActionRemoteProtocol",
            AimFacing = "Modules.Actions.AimFacing",
            AimSolver = "Modules.Actions.AimSolver",
            AssistedPass = "Modules.Actions.AssistedPass",
            BallHitStamina = "Modules.Actions.BallHitStamina",
            BicycleKick = "Modules.Actions.BicycleKick",
            ChargePathVelocity = "Modules.Actions.ChargePathVelocity",
            Dodge = "Modules.Actions.Dodge",
            EndpointAim = "Modules.Actions.EndpointAim",
            GoalkeeperActions = "Modules.Actions.GoalkeeperActions",
            GoalkeeperDive = "Modules.Actions.GoalkeeperDive",
            GoalkeeperDiveAssist = "Modules.Actions.GoalkeeperDiveAssist",
            Headbutt = "Modules.Actions.Headbutt",
            Kick = "Modules.Actions.Kick",
            KickCore = "Modules.Actions.KickCore",
            KickPowerups = "Modules.Actions.KickPowerups",
            Pass = "Modules.Actions.Pass",
            RainbowFlick = "Modules.Actions.RainbowFlick",
            ServerCooldownGrace = "Modules.Actions.ServerCooldownGrace",
            Shoot = "Modules.Actions.Shoot",
            ShotAimAssist = "Modules.Actions.ShotAimAssist",
            SlideTackle = "Modules.Actions.SlideTackle",
            Sprint = "Modules.Actions.Sprint",
            Throw = "Modules.Actions.Throw",

            BallIds = "Modules.Ball.BallIds",
            BallCarry = "Modules.Ball.Carry",
            FlightSampling = "Modules.Ball.FlightSampling",
            LandingIndicator = "Modules.Ball.LandingIndicator",
            BallOwnership = "Modules.Ball.Ownership",
            BallPhysics = "Modules.Ball.Physics",
            BallReceiving = "Modules.Ball.Receiving",
            VolleyLockOn = "Modules.Ball.VolleyLockOn",

            Actors = "Modules.Characters.Actors",
            CharacterControllers = "Modules.Characters.CharacterControllers",
            CharacterMotion = "Modules.Characters.CharacterMotion",
            CombatHitboxes = "Modules.Characters.CombatHitboxes",
            CombatHitboxQuery = "Modules.Characters.CombatHitboxQuery",
            Grounding = "Modules.Characters.Grounding",
            LocalMovementGuard = "Modules.Characters.LocalMovementGuard",
            Ragdoll = "Modules.Characters.Ragdoll",
            Stun = "Modules.Characters.Stun",

            CurvedKicks = "Modules.CurvedKicks",
            Controls = "Modules.Gameplay.Controls",
            FieldBoundaryWorld = "Modules.Gameplay.FieldBoundaryWorld",
            FieldMarkers = "Modules.Gameplay.FieldMarkers",
            FieldSettings = "Modules.Gameplay.FieldSettings",
            GoalkeeperPositioning = "Modules.Gameplay.GoalkeeperPositioning",
            GoalkeeperPrediction = "Modules.Gameplay.GoalkeeperPrediction",
            HitboxSettings = "Modules.Gameplay.HitboxSettings",
            Keybinds = "Modules.Gameplay.Keybinds",
            MatchSettings = "Modules.Gameplay.MatchSettings",
            PracticeBoundaryWorld = "Modules.Gameplay.PracticeBoundaryWorld",
            TuningScope = "Modules.Gameplay.TuningScope",
            ActorTargeting = "Modules.Items.ActorTargeting",
            BarricadeStrikes = "Modules.Items.BarricadeStrikes",
            NetworkSettings = "Modules.NetworkSettings",
            PlayerSettings = "Modules.PlayerSettings",
            Colors = "Modules.Visual.Colors",
            LibrariesInput = "Libraries.Input",

            ClientActorTeams = "Client.Gameplay.ActorTeams",
            ClientBallRenderer = "Client.Gameplay.Ball.Renderer",
            ClientAim = "Client.Gameplay.Actions.Aim",
            ClientChargePathPreview = "Client.Gameplay.Actions.ChargePathPreview",
            ClientDodge = "Client.Gameplay.Actions.Dodge",
            ClientGoalkeeperDivePresentation = "Client.Gameplay.Actions.GoalkeeperDivePresentation",
            ClientPass = "Client.Gameplay.Actions.Pass",
            ClientShoot = "Client.Gameplay.Actions.Shoot",
            ClientSlideTackle = "Client.Gameplay.Actions.SlideTackleInput",
            ClientTackleEffects = "Client.Gameplay.Actions.TackleEffects",
            ClientVolleyOpportunity = "Client.Gameplay.Actions.VolleyOpportunity",
            ClientKickoffFreeze = "Client.Gameplay.KickoffFreeze",
            ClientCameraOffset = "Client.Gameplay.Player.CameraOffsetController",
            ClientGoalkeeperRole = "Client.Gameplay.Player.GoalkeeperRole",
            ClientMovement = "Client.Gameplay.Player.Movement",
            ClientSprint = "Client.Gameplay.Player.Sprint",
            ClientTurnControl = "Client.Gameplay.Player.TurnControl",
            ClientPracticeSession = "Client.Gameplay.PracticeSession",
            ClientGoalReplay = "Client.Gameplay.Replay.GoalReplay",
            ClientTutorialSession = "Client.Gameplay.TutorialSession",
            ClientReticle = "Client.Interface.Reticle",
            ClientMotionSmoothing = "Client.Player.CharacterMotionSmoothing",
        }

        return GameModules
    end)

    --========================================================================
    -- MODULE: Bridge/MatchBridge
    --========================================================================
    LouisHub.Define("Bridge/MatchBridge", function(Require)
        local Janitor = Require("Core/Janitor")
        local Signal = Require("Core/Signal")
        local GameModules = Require("Bridge/GameModules")

        local MatchBridge = {}
        MatchBridge.__index = MatchBridge

        function MatchBridge.new()
            return setmetatable({
                _janitor = Janitor.new(),
                _localPlayer = Players and Players.LocalPlayer or nil,
                _matchState = nil,
                _isGoalkeeper = false,
                _localTeamName = nil,
                _playerTeams = {},
                _playerPositions = {},
                _isRainbowFlickUnlocked = false,
                RoleChanged = Signal.new(),
                MatchStateChanged = Signal.new(),
                GoalAnnounced = Signal.new(),
            }, MatchBridge)
        end

        function MatchBridge:_updateGoalkeeperFlag()
            local isGk = false
            local gkRole = GameModules.Get(GameModules.Paths.ClientGoalkeeperRole)
            if gkRole and type(gkRole.IsGoalkeeper) == "function" then
                local ok, res = pcall(gkRole.IsGoalkeeper)
                if ok and res == true then
                    isGk = true
                end
            end
            if not isGk and self._localPlayer and self._localPlayer.Character then
                local ms = GameModules.Get(GameModules.Paths.MatchSettings)
                local attrName = (ms and ms.Constants and ms.Constants.GoalkeeperRoleAttributeName) or "ActiveGoalkeeper"
                isGk = self._localPlayer.Character:GetAttribute(attrName) == true
            end
            if self._isGoalkeeper ~= isGk then
                self._isGoalkeeper = isGk
                self.RoleChanged:Fire(isGk)
            end
        end

        function MatchBridge:_bindCharacter(char)
            self._janitor:Remove("CharRoleAttr")
            self:_updateGoalkeeperFlag()
            if not char then
                return
            end
            local ms = GameModules.Get(GameModules.Paths.MatchSettings)
            local attrName = (ms and ms.Constants and ms.Constants.GoalkeeperRoleAttributeName) or "ActiveGoalkeeper"
            self._janitor:Connect(char:GetAttributeChangedSignal(attrName), function()
                self:_updateGoalkeeperFlag()
            end, "CharRoleAttr")
        end

        function MatchBridge:Start()
            if not self._localPlayer and Players then
                self._localPlayer = Players.LocalPlayer
            end
            if self._localPlayer then
                if self._localPlayer.Character then
                    self:_bindCharacter(self._localPlayer.Character)
                end
                self._janitor:Connect(self._localPlayer.CharacterAdded, function(char)
                    self:_bindCharacter(char)
                end, "CharAdded")
                self._janitor:Connect(self._localPlayer.CharacterRemoving, function()
                    self:_bindCharacter(nil)
                end, "CharRemoving")
            end

            local matchStateRemote = GameModules.GetRemote("Match", "State")
            if matchStateRemote and matchStateRemote.OnClientEvent then
                self._janitor:Connect(matchStateRemote.OnClientEvent, function(payload)
                    if type(payload) ~= "table" then
                        return
                    end
                    if payload.LocalTeamName ~= nil or payload.PlayerTeams ~= nil or payload.PlayerPositions ~= nil then
                        self._matchState = payload
                        if payload.LocalTeamName ~= nil then
                            self._localTeamName = payload.LocalTeamName
                        end
                        if type(payload.PlayerTeams) == "table" then
                            self._playerTeams = payload.PlayerTeams
                        end
                        if type(payload.PlayerPositions) == "table" then
                            self._playerPositions = payload.PlayerPositions
                        end
                        if payload.IsRainbowFlickUnlocked ~= nil then
                            self._isRainbowFlickUnlocked = payload.IsRainbowFlickUnlocked == true
                        end
                        self.MatchStateChanged:Fire(payload)
                    elseif payload.Kind == nil then
                        self._matchState = payload
                        self.MatchStateChanged:Fire(payload)
                    end
                end, "MatchStateRemote")
            end

            local goalRemote = GameModules.GetRemote("Ball", "GoalAnnouncement")
            if goalRemote and goalRemote.OnClientEvent then
                self._janitor:Connect(goalRemote.OnClientEvent, function(payload)
                    self.GoalAnnounced:Fire(payload)
                end, "GoalAnnouncementRemote")
            end
        end

        function MatchBridge:Refresh()
            self:_updateGoalkeeperFlag()
        end

        function MatchBridge:IsGoalkeeper()
            self:_updateGoalkeeperFlag()
            return self._isGoalkeeper
        end

        function MatchBridge:GetRoleName()
            return self:IsGoalkeeper() and "Goalkeeper" or "Striker"
        end

        function MatchBridge:GetLocalTeamName()
            local actorTeams = GameModules.Get(GameModules.Paths.ClientActorTeams)
            if actorTeams and type(actorTeams.GetActorTeamName) == "function" and self._localPlayer then
                local ok, team = pcall(actorTeams.GetActorTeamName, self._localPlayer)
                if ok and team then
                    return team
                end
            end
            if self._localTeamName then
                return self._localTeamName
            end
            if self._localPlayer then
                return self._playerTeams[tostring(self._localPlayer.UserId)]
            end
            return nil
        end

        function MatchBridge:GetActorTeamName(actor)
            local actorTeams = GameModules.Get(GameModules.Paths.ClientActorTeams)
            if actorTeams and type(actorTeams.GetActorTeamName) == "function" and actor then
                local ok, team = pcall(actorTeams.GetActorTeamName, actor)
                if ok and team then
                    return team
                end
            end
            local actors = GameModules.Get(GameModules.Paths.Actors)
            local uid = actors and actors.GetUserId and actors.GetUserId(actor) or (actor and actor.UserId)
            if uid then
                return self._playerTeams[tostring(uid)]
            end
            return nil
        end

        function MatchBridge:GetActorPositionName(userId)
            if userId == nil then
                return nil
            end
            return self._playerPositions[tostring(userId)]
        end

        function MatchBridge:GetOpposingTeamName(teamName)
            local team = teamName or self:GetLocalTeamName()
            if not team then
                return nil
            end
            local ms = GameModules.Get(GameModules.Paths.MatchSettings)
            if ms and type(ms.GetOpposingTeamName) == "function" then
                return ms.GetOpposingTeamName(team)
            end
            return (team == "Team1") and "Team2" or "Team1"
        end

        function MatchBridge:GetOpposingGoalParts()
            local tutorial = GameModules.Get(GameModules.Paths.ClientTutorialSession)
            if tutorial and type(tutorial.GetGoalPart) == "function" then
                local ok, tutGoal = pcall(tutorial.GetGoalPart)
                if ok and tutGoal then
                    return { tutGoal }
                end
            end
            local practice = GameModules.Get(GameModules.Paths.ClientPracticeSession)
            if practice and type(practice.GetGoalParts) == "function" then
                local ok, pracGoals = pcall(practice.GetGoalParts)
                if ok and pracGoals and #pracGoals > 0 then
                    return pracGoals
                end
            end
            local myTeam = self:GetLocalTeamName()
            if not myTeam then
                return {}
            end
            local oppTeam = self:GetOpposingTeamName(myTeam)
            local map = workspace:FindFirstChild("Map")
            local data = map and map:FindFirstChild("Data")
            local teamFolder = data and oppTeam and data:FindFirstChild(oppTeam)
            local goal = teamFolder and teamFolder:FindFirstChild("Goal")
            if goal and goal:IsA("BasePart") then
                return { goal }
            end
            return {}
        end

        function MatchBridge:GetDefendedGoalPart()
            local practice = GameModules.Get(GameModules.Paths.ClientPracticeSession)
            if practice and type(practice.GetDefendedGoalPart) == "function" then
                local ok, pGoal = pcall(practice.GetDefendedGoalPart)
                if ok and pGoal then
                    return pGoal
                end
            end
            local myTeam = self:GetLocalTeamName()
            if not myTeam then
                return nil
            end
            local map = workspace:FindFirstChild("Map")
            local data = map and map:FindFirstChild("Data")
            local teamFolder = data and myTeam and data:FindFirstChild(myTeam)
            local goal = teamFolder and teamFolder:FindFirstChild("Goal")
            if goal and goal:IsA("BasePart") then
                return goal
            end
            return nil
        end

        function MatchBridge:IsKickoffFrozen()
            local kf = GameModules.Get(GameModules.Paths.ClientKickoffFreeze)
            if kf and type(kf.IsFrozen) == "function" then
                local ok, frozen = pcall(kf.IsFrozen)
                if ok then
                    return frozen == true
                end
            end
            return false
        end

        function MatchBridge:IsRainbowFlickUnlocked()
            if self._isRainbowFlickUnlocked then
                return true
            end
            local controls = GameModules.Get(GameModules.Paths.Controls)
            if controls and type(controls.IsRainbowFlickUnlocked) == "function" then
                local ok, res = pcall(controls.IsRainbowFlickUnlocked)
                if ok and res == true then
                    return true
                end
            end
            return false
        end

        function MatchBridge:AreItemsEnabled()
            local ms = GameModules.Get(GameModules.Paths.MatchSettings)
            if ms and type(ms.AreItemsEnabled) == "function" then
                local ok, res = pcall(ms.AreItemsEnabled)
                if ok then
                    return res == true
                end
            end
            return true
        end

        function MatchBridge:AreOwnGoalsEnabled()
            local ms = GameModules.Get(GameModules.Paths.MatchSettings)
            if ms and type(ms.AreOwnGoalsEnabled) == "function" then
                local ok, res = pcall(ms.AreOwnGoalsEnabled)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function MatchBridge:GetMatchState()
            return self._matchState
        end

        function MatchBridge:Destroy()
            self.RoleChanged:Destroy()
            self.MatchStateChanged:Destroy()
            self.GoalAnnounced:Destroy()
            self._janitor:Destroy()
        end

        return MatchBridge
    end)

    --========================================================================
    -- MODULE: Bridge/BallBridge
    --========================================================================
    LouisHub.Define("Bridge/BallBridge", function(Require)
        local Janitor = Require("Core/Janitor")
        local Signal = Require("Core/Signal")
        local GameModules = Require("Bridge/GameModules")

        local BallBridge = {}
        BallBridge.__index = BallBridge

        function BallBridge.new()
            return setmetatable({
                _janitor = Janitor.new(),
                _localPlayer = Players and Players.LocalPlayer or nil,
                _lastGoalCrossing = nil,
                PresentationEvent = Signal.new(),
                BallStateReceived = Signal.new(),
            }, BallBridge)
        end

        function BallBridge:Start()
            local function onPresentation(eventType, userId, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21)
                if type(eventType) ~= "string" then
                    return
                end
                if eventType == "KickChargeStarted" or eventType == "KickChargeUpdated" or eventType == "KickReleased" or eventType == "KickChargeCanceled" then
                    self.PresentationEvent:Fire({
                        EventType = eventType,
                        UserId = userId,
                        PassType = a1,
                        AnimDirection = a2,
                        ChargeSeconds = a3,
                        AimDirection = a4,
                        ReportedVelocity = a6,
                        StartedAt = a7,
                        IsActive = a8 == true,
                        ActionId = a9,
                        TargetPosition = a10,
                        PresentationId = a11,
                        TargetUserId = a12,
                        Sequence = a13,
                        IsBicycleKick = a14 == true,
                        KickDirection = a15,
                        Curve = a16,
                        BallId = a19,
                        BlockedGoalTeamName = a20,
                        ExtraData = a21,
                        ReceivedAt = os.clock(),
                    })
                elseif eventType == "TackleStarted" then
                    self.PresentationEvent:Fire({
                        EventType = eventType,
                        UserId = userId,
                        DurationSeconds = a1,
                        AimDirection = a2,
                        StartedAt = a7,
                        ReceivedAt = os.clock(),
                    })
                elseif eventType == "GoalkeeperDiveStarted" or eventType == "RainbowFlickStarted" then
                    self.PresentationEvent:Fire({
                        EventType = eventType,
                        UserId = userId,
                        Arg1 = a1,
                        StartedAt = a7 or a1,
                        ReceivedAt = os.clock(),
                    })
                end
            end

            local teRemote = GameModules.GetRemote("Ball", "TackleEffect")
            if teRemote and teRemote.OnClientEvent then
                self._janitor:Connect(teRemote.OnClientEvent, onPresentation, "BallTackleEffect")
            end

            local apRemote = GameModules.GetRemote("Ball", "ActionPresentationUpdate")
            if apRemote and apRemote.OnClientEvent then
                self._janitor:Connect(apRemote.OnClientEvent, onPresentation, "BallActionPres")
            end

            local stateRemote = GameModules.GetRemote("Ball", "State")
            if stateRemote and stateRemote.OnClientEvent then
                self._janitor:Connect(stateRemote.OnClientEvent, function(payload)
                    if type(payload) ~= "table" then
                        return
                    end
                    if payload.GoalCrossingEvaluated and payload.GoalCrossingPosition then
                        self._lastGoalCrossing = {
                            BallId = payload.BallId,
                            Position = payload.GoalCrossingPosition,
                            Time = payload.GoalCrossingTime,
                            GoalPart = payload.GoalCrossingGoalPart,
                            ReceivedAt = os.clock(),
                        }
                    elseif payload.Kind == "Owned" or payload.Kind == "Removed" then
                        self._lastGoalCrossing = nil
                    end
                    self.BallStateReceived:Fire(payload)
                end, "BallStateEvent")
            end
        end

        function BallBridge:GetLastServerGoalCrossing()
            return self._lastGoalCrossing
        end

        function BallBridge:GetServerTime()
            local smoothing = GameModules.Get(GameModules.Paths.ClientMotionSmoothing)
            if smoothing and type(smoothing.GetSmoothedServerTime) == "function" then
                local ok, t = pcall(smoothing.GetSmoothedServerTime)
                if ok and type(t) == "number" then
                    return t
                end
            end
            local ok, srvTime = pcall(function()
                return workspace:GetServerTimeNow()
            end)
            return (ok and srvTime) or os.clock()
        end

        function BallBridge:GetRenderer()
            return GameModules.Get(GameModules.Paths.ClientBallRenderer)
        end

        function BallBridge:GetBallInstance()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetBall) == "function" then
                local ok, b = pcall(renderer.GetBall)
                if ok then
                    return b
                end
            end
            return nil
        end

        function BallBridge:GetMatchBallId()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetMatchBallId) == "function" then
                local ok, id = pcall(renderer.GetMatchBallId)
                if ok and id then
                    return id
                end
            end
            return "MainMatch"
        end

        function BallBridge:GetOwnerUserId()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetOwnedUserId) == "function" then
                local ok, uid = pcall(renderer.GetOwnedUserId)
                if ok then
                    return uid
                end
            end
            return nil
        end

        function BallBridge:IsLocalOwner()
            if not self._localPlayer then
                self._localPlayer = Players and Players.LocalPlayer or nil
            end
            if not self._localPlayer then
                return false
            end
            local renderer = self:GetRenderer()
            if renderer and type(renderer.IsBoundBallOwnedBy) == "function" then
                local ok, res = pcall(renderer.IsBoundBallOwnedBy, self._localPlayer.UserId)
                if ok then
                    return res == true
                end
            end
            return self:GetOwnerUserId() == self._localPlayer.UserId
        end

        function BallBridge:GetPosition()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetPosition) == "function" then
                local ok, pos = pcall(renderer.GetPosition)
                if ok and pos then
                    return pos
                end
            end
            local ball = self:GetBallInstance()
            return ball and ball.Position or nil
        end

        function BallBridge:GetVelocity()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetVelocity) == "function" then
                local ok, vel = pcall(renderer.GetVelocity)
                if ok and vel then
                    return vel
                end
            end
            return Vector3.new(0, 0, 0)
        end

        function BallBridge:GetAuthoritativeState()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetAuthoritativeMovementState) == "function" then
                local ok, state, boundaryWorld = pcall(renderer.GetAuthoritativeMovementState)
                if ok and state then
                    return state, boundaryWorld
                end
            end
            if renderer and type(renderer.GetMovementState) == "function" then
                local ok, state, boundaryWorld = pcall(renderer.GetMovementState)
                if ok then
                    return state, boundaryWorld
                end
            end
            return nil, nil
        end

        function BallBridge:GetChargeBoundaryWorld(teamOrPlayer, ballId)
            local preview = GameModules.Get(GameModules.Paths.ClientChargePathPreview)
            local targetId = ballId or self:GetMatchBallId()
            if preview and type(preview.GetChargeBoundaryWorld) == "function" then
                local ok, world = pcall(preview.GetChargeBoundaryWorld, teamOrPlayer or self._localPlayer, targetId)
                if ok and world then
                    return world
                end
            end
            local _, authWorld = self:GetAuthoritativeState()
            if authWorld then
                return authWorld
            end
            local fbw = GameModules.Get(GameModules.Paths.FieldBoundaryWorld)
            if fbw and type(fbw.GetBoundaryWorld) == "function" then
                local ok, world = pcall(fbw.GetBoundaryWorld)
                if ok and world then
                    return world
                end
            end
            return nil
        end

        function BallBridge:GetVolleyLockUserId()
            local renderer = self:GetRenderer()
            if renderer and type(renderer.GetVolleyLockUserId) == "function" then
                local ok, uid = pcall(renderer.GetVolleyLockUserId)
                if ok then
                    return uid
                end
            end
            local state = self:GetAuthoritativeState()
            return state and state.VolleyUserId or nil
        end

        function BallBridge:GetBallRadius()
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)
            return (physics and physics.BallRadius) or 1
        end

        function BallBridge:GetSnapshot()
            local state, boundary = self:GetAuthoritativeState()
            local pos = self:GetPosition()
            local vel = self:GetVelocity()
            local ownerId = self:GetOwnerUserId()
            return {
                BallId = self:GetMatchBallId(),
                BallPart = self:GetBallInstance(),
                Position = pos,
                Velocity = vel,
                Speed = vel and vel.Magnitude or 0,
                OwnerUserId = ownerId,
                IsLocalOwner = self:IsLocalOwner(),
                VolleyUserId = self:GetVolleyLockUserId(),
                Mode = state and state.Mode or (ownerId and "Owned" or "Unknown"),
                Spin = state and state.Spin or Vector3.new(0, 0, 0),
                State = state,
                BoundaryWorld = boundary,
                ServerTime = self:GetServerTime(),
            }
        end

        function BallBridge:Destroy()
            self.PresentationEvent:Destroy()
            self.BallStateReceived:Destroy()
            self._janitor:Destroy()
        end

        return BallBridge
    end)

    --========================================================================
    -- MODULE: Bridge/PlayerBridge
    --========================================================================
    LouisHub.Define("Bridge/PlayerBridge", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local PlayerBridge = {}
        PlayerBridge.__index = PlayerBridge

        function PlayerBridge.new(matchBridge)
            return setmetatable({
                _localPlayer = Players and Players.LocalPlayer or nil,
                _matchBridge = matchBridge,
            }, PlayerBridge)
        end

        function PlayerBridge:GetLocalPlayer()
            if not self._localPlayer and Players then
                self._localPlayer = Players.LocalPlayer
            end
            return self._localPlayer
        end

        function PlayerBridge:GetCharacter()
            local lp = self:GetLocalPlayer()
            return lp and lp.Character or nil
        end

        function PlayerBridge:GetRoot()
            local char = self:GetCharacter()
            if not char then
                return nil
            end
            return char:FindFirstChild("HumanoidRootPart")
        end

        function PlayerBridge:GetHumanoid()
            local char = self:GetCharacter()
            if not char then
                return nil
            end
            return char:FindFirstChildOfClass("Humanoid")
        end

        function PlayerBridge:GetFlatVelocity()
            local root = self:GetRoot()
            if not root then
                return Vector3.new(0, 0, 0)
            end
            local v = root.AssemblyLinearVelocity
            return Vector3.new(v.X, 0, v.Z)
        end

        function PlayerBridge:GetMoveCommand()
            local char = self:GetCharacter()
            local cc = GameModules.Get(GameModules.Paths.CharacterControllers)
            if char and cc and type(cc.GetMoveCommand) == "function" then
                local ok, vec = pcall(cc.GetMoveCommand, char)
                if ok and typeof(vec) == "Vector3" then
                    return vec
                end
            end
            local hum = self:GetHumanoid()
            return hum and hum.MoveDirection or Vector3.new(0, 0, 0)
        end

        function PlayerBridge:GetReticleAimRay()
            local reticle = GameModules.Get(GameModules.Paths.ClientReticle)
            if reticle and type(reticle.GetCameraAimRayWithoutHit) == "function" then
                local ok, ray = pcall(reticle.GetCameraAimRayWithoutHit)
                if ok and type(ray) == "table" then
                    return ray
                end
            end
            return nil
        end

        function PlayerBridge:IsLanded()
            local char = self:GetCharacter()
            local hum = self:GetHumanoid()
            if not char or not hum then
                return false
            end
            local cc = GameModules.Get(GameModules.Paths.CharacterControllers)
            if cc and type(cc.IsLanded) == "function" then
                local ok, res = pcall(cc.IsLanded, char, hum)
                if ok then
                    return res == true
                end
            end
            local state = hum:GetState()
            return state ~= Enum.HumanoidStateType.Jumping and state ~= Enum.HumanoidStateType.Freefall
        end

        function PlayerBridge:IsRagdolled()
            local char = self:GetCharacter()
            local lp = self:GetLocalPlayer()
            local ragdoll = GameModules.Get(GameModules.Paths.Ragdoll)
            if ragdoll and type(ragdoll.IsActorRagdolled) == "function" and lp then
                local ok, res = pcall(ragdoll.IsActorRagdolled, lp, char)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:IsStunned()
            local char = self:GetCharacter()
            local lp = self:GetLocalPlayer()
            local stun = GameModules.Get(GameModules.Paths.Stun)
            if stun and type(stun.IsActorStunned) == "function" and lp then
                local ok, res = pcall(stun.IsActorStunned, lp, char)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:IsDribbling()
            local clientDodge = GameModules.Get(GameModules.Paths.ClientDodge)
            if clientDodge and type(clientDodge.IsDribbling) == "function" then
                local ok, res = pcall(clientDodge.IsDribbling)
                if ok and res == true then
                    return true
                end
            end
            local char = self:GetCharacter()
            local modDodge = GameModules.Get(GameModules.Paths.Dodge)
            if char and modDodge and type(modDodge.IsDribbling) == "function" then
                local ok, res = pcall(modDodge.IsDribbling, char)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:IsSliding()
            local clientTackle = GameModules.Get(GameModules.Paths.ClientSlideTackle)
            if clientTackle and type(clientTackle.IsSlideTackling) == "function" then
                local ok, res = pcall(clientTackle.IsSlideTackling)
                if ok and res == true then
                    return true
                end
            end
            local char = self:GetCharacter()
            local modTackle = GameModules.Get(GameModules.Paths.SlideTackle)
            if char and modTackle and type(modTackle.GetSlidingUntil) == "function" then
                local ok, res = pcall(modTackle.GetSlidingUntil, char)
                if ok then
                    return res ~= nil
                end
            end
            return false
        end

        function PlayerBridge:IsChargingKickOrPass()
            local shoot = GameModules.Get(GameModules.Paths.ClientShoot)
            if shoot and type(shoot.IsCharging) == "function" then
                local ok, res = pcall(shoot.IsCharging)
                if ok and res == true then
                    return true
                end
            end
            local pass = GameModules.Get(GameModules.Paths.ClientPass)
            if pass and type(pass.IsCharging) == "function" then
                local ok, res = pcall(pass.IsCharging)
                if ok and res == true then
                    return true
                end
            end
            return false
        end

        function PlayerBridge:HasKickBlock()
            local lp = self:GetLocalPlayer()
            local locks = GameModules.Get(GameModules.Paths.ActionLocks)
            if locks and type(locks.HasKickBlock) == "function" and lp then
                local ok, res = pcall(locks.HasKickBlock, lp)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:HasTackleBlock()
            local lp = self:GetLocalPlayer()
            local locks = GameModules.Get(GameModules.Paths.ActionLocks)
            if locks and type(locks.HasTackleBlock) == "function" and lp then
                local ok, res = pcall(locks.HasTackleBlock, lp)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:HasDodgeBlock()
            local lp = self:GetLocalPlayer()
            local locks = GameModules.Get(GameModules.Paths.ActionLocks)
            if locks and type(locks.HasDodgeBlock) == "function" and lp then
                local ok, res = pcall(locks.HasDodgeBlock, lp)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:HasGoalkeeperDiveBlock(volleyUserId)
            local lp = self:GetLocalPlayer()
            local locks = GameModules.Get(GameModules.Paths.ActionLocks)
            if locks and type(locks.HasGoalkeeperDiveBlock) == "function" and lp then
                local ok, res = pcall(locks.HasGoalkeeperDiveBlock, lp, volleyUserId)
                if ok then
                    return res == true
                end
            end
            return false
        end

        function PlayerBridge:GetStamina()
            local clientSprint = GameModules.Get(GameModules.Paths.ClientSprint)
            if clientSprint and type(clientSprint.GetStamina) == "function" then
                local ok, val = pcall(clientSprint.GetStamina)
                if ok and type(val) == "number" then
                    return val
                end
            end
            return 1
        end

        function PlayerBridge:IsSprinting()
            local clientSprint = GameModules.Get(GameModules.Paths.ClientSprint)
            if clientSprint and type(clientSprint.IsSprinting) == "function" then
                local ok, val = pcall(clientSprint.IsSprinting)
                if ok then
                    return val == true
                end
            end
            return false
        end

        function PlayerBridge:GetDodgeBoostRemaining()
            local char = self:GetCharacter()
            local modSprint = GameModules.Get(GameModules.Paths.Sprint)
            if char and modSprint and type(modSprint.GetDodgeBoostUntil) == "function" then
                local ok, untilTime = pcall(modSprint.GetDodgeBoostUntil, char)
                if ok and type(untilTime) == "number" then
                    local now = workspace:GetServerTimeNow()
                    return math.max(0, untilTime - now)
                end
            end
            return 0
        end

        function PlayerBridge:GetPowerupMultiplier()
            local lp = self:GetLocalPlayer()
            local kp = GameModules.Get(GameModules.Paths.KickPowerups)
            if kp and type(kp.GetMultiplier) == "function" and lp then
                local ok, mul = pcall(kp.GetMultiplier, lp)
                if ok and type(mul) == "number" then
                    return mul
                end
            end
            return 1
        end

        function PlayerBridge:CanUseRainbowFlick()
            local lp = self:GetLocalPlayer()
            if not lp then
                return false
            end
            if self._matchBridge and (self._matchBridge:IsGoalkeeper() or not self._matchBridge:IsRainbowFlickUnlocked()) then
                return false
            end
            if self:IsRagdolled() or self:HasKickBlock() then
                return false
            end
            local rf = GameModules.Get(GameModules.Paths.RainbowFlick)
            if rf and type(rf.IsWindingUp) == "function" then
                local ok, winding = pcall(rf.IsWindingUp, lp)
                if ok and winding then
                    return false
                end
            end
            local controls = GameModules.Get(GameModules.Paths.Controls)
            if controls and type(controls.IsAvailable) == "function" then
                local ok, avail = pcall(controls.IsAvailable, "RainbowFlick")
                if ok and avail == false then
                    return false
                end
            end
            return true
        end

        function PlayerBridge:GetAllActorsSnapshot()
            local actorsMod = GameModules.Get(GameModules.Paths.Actors)
            local charMotion = GameModules.Get(GameModules.Paths.CharacterMotion)
            local ms = GameModules.Get(GameModules.Paths.MatchSettings)
            local slideTackle = GameModules.Get(GameModules.Paths.SlideTackle)
            local ragdoll = GameModules.Get(GameModules.Paths.Ragdoll)
            local stun = GameModules.Get(GameModules.Paths.Stun)

            local myTeam = self._matchBridge and self._matchBridge:GetLocalTeamName() or nil
            local models = {}
            if actorsMod and type(actorsMod.GetAllCharacterModels) == "function" then
                local ok, list = pcall(actorsMod.GetAllCharacterModels)
                if ok and type(list) == "table" then
                    models = list
                end
            end

            local teammates = {}
            local enemies = {}
            local enemyGoalkeeper = nil
            local fallbackGk = nil
            local myChar = self:GetCharacter()

            for _, char in ipairs(models) do
                if char and char.Parent and char ~= myChar then
                    local actor = (actorsMod and actorsMod.GetFromCharacter) and actorsMod.GetFromCharacter(char) or char
                    local userId = (actorsMod and actorsMod.GetUserId) and actorsMod.GetUserId(actor) or nil
                    local root = char:FindFirstChild("HumanoidRootPart")
                    local hum = char:FindFirstChildOfClass("Humanoid")

                    local pos = (charMotion and charMotion.GetPosition and charMotion.GetPosition(char))
                        or (root and root.Position)
                    local vel = (charMotion and charMotion.GetVelocity and charMotion.GetVelocity(char))
                        or (root and root.AssemblyLinearVelocity)
                        or Vector3.new(0, 0, 0)
                    local cf = (charMotion and charMotion.GetCFrame and charMotion.GetCFrame(char))
                        or (root and root.CFrame)

                    if pos and hum and hum.Health > 0 then
                        local teamName = self._matchBridge and self._matchBridge:GetActorTeamName(actor) or nil
                        local posName = self._matchBridge and self._matchBridge:GetActorPositionName(userId) or nil
                        local hasGkAttr = (ms and ms.IsGoalkeeperCharacter and ms.IsGoalkeeperCharacter(char)) == true
                        local isGk = hasGkAttr or (posName == "Goalkeeper")
                        local slidingUntil = (slideTackle and slideTackle.GetSlidingUntil) and slideTackle.GetSlidingUntil(char) or nil
                        local isSliding = slidingUntil ~= nil
                        local isRagdolled = (ragdoll and ragdoll.IsActorRagdolled and ragdoll.IsActorRagdolled(actor, char)) == true
                        local isStunned = (stun and stun.IsActorStunned and stun.IsActorStunned(actor, char)) == true

                        local info = {
                            Actor = actor,
                            Character = char,
                            UserId = userId,
                            DisplayName = hum.DisplayName ~= "" and hum.DisplayName or char.Name,
                            Root = root,
                            Humanoid = hum,
                            Position = pos,
                            CFrame = cf,
                            Velocity = vel,
                            TeamName = teamName,
                            PositionName = posName,
                            HasActiveGkRole = hasGkAttr,
                            IsGoalkeeper = isGk,
                            IsSliding = isSliding,
                            SlidingUntil = slidingUntil,
                            IsRagdolled = isRagdolled,
                            IsStunned = isStunned,
                        }

                        if myTeam and teamName == myTeam then
                            table.insert(teammates, info)
                        elseif myTeam and teamName and teamName ~= myTeam then
                            table.insert(enemies, info)
                            if hasGkAttr then
                                enemyGoalkeeper = info
                            elseif isGk and not fallbackGk then
                                fallbackGk = info
                            end
                        end
                    end
                end
            end

            if not enemyGoalkeeper then
                enemyGoalkeeper = fallbackGk
            end

            return {
                Teammates = teammates,
                Enemies = enemies,
                EnemyGoalkeeper = enemyGoalkeeper,
            }
        end

        function PlayerBridge:Destroy()
        end

        return PlayerBridge
    end)

    --========================================================================
    -- BOOTSTRAP PART 1
    --========================================================================
    local StoreClass = LouisHub.Require("Core/Store")
    local LocaleClass = LouisHub.Require("Core/Locale")
    local HookGuardClass = LouisHub.Require("Core/HookGuard")
    local SchedulerClass = LouisHub.Require("Core/Scheduler")
    local MatchBridgeClass = LouisHub.Require("Bridge/MatchBridge")
    local BallBridgeClass = LouisHub.Require("Bridge/BallBridge")
    local PlayerBridgeClass = LouisHub.Require("Bridge/PlayerBridge")

    local store = StoreClass.new()
    local locale = LocaleClass.new(store)
    local hookGuard = HookGuardClass.new(store)
    local scheduler = SchedulerClass.new("LouisHub")
    local matchBridge = MatchBridgeClass.new()
    local ballBridge = BallBridgeClass.new()
    local playerBridge = PlayerBridgeClass.new(matchBridge)

    matchBridge:Start()
    ballBridge:Start()
    scheduler:Start()

    LouisHub.Context = {
        Store = store,
        Locale = locale,
        HookGuard = hookGuard,
        Scheduler = scheduler,
        Match = matchBridge,
        Ball = ballBridge,
        Player = playerBridge,
        Players = Players,
        RunService = RunService,
        UserInputService = UserInputService,
        HttpService = HttpService,
        GuiService = GuiService,
    }

    LouisHub.OnDestroy(function()
        pcall(function() hookGuard:Destroy() end)
        pcall(function() scheduler:Destroy() end)
        pcall(function() matchBridge:Destroy() end)
        pcall(function() ballBridge:Destroy() end)
        pcall(function() playerBridge:Destroy() end)
        pcall(function() store:Destroy() end)
    end)

    print(string.format("[LouisHub v%s] Part 1/4 initialized (Lang: %s | Bypass: %s | MonkeyPatch: %s)",
        LouisHub.Version,
        tostring(store:Get("Meta.Language")),
        tostring(store:Get("Meta.BypassMode")),
        tostring(store:Get("Meta.MonkeyPatchMode"))
    ))
end

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.2.0
-- PART 2/4: PHYSICS, THROTTLED ANTI-GK SOLVER, VOLLEY, PASS, TACKLE &
--           COMPLETE DMC GOALKEEPER ENGINE
-- Requires Part 1/4 loaded in getgenv().LouisHub
--============================================================================
do
    local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
    local LouisHub = GlobalEnv.LouisHub

    if type(LouisHub) ~= "table" or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1]) then
        error("[LouisHub] Part 1/4 must be executed before Part 2/4!", 2)
    end

    local Players = LouisHub.SafeService("Players")
    local UserInputService = LouisHub.SafeService("UserInputService")

    local function clearTable(tbl)
        if type(table.clear) == "function" then
            table.clear(tbl)
            return
        end
        for k in pairs(tbl) do
            tbl[k] = nil
        end
    end

    local function clamp01(v)
        return math.clamp(v, 0, 1)
    end

    local function flatVec(v)
        return Vector3.new(v.X, 0, v.Z)
    end

    local function flatUnit(v, fallback)
        if typeof(v) ~= "Vector3" then
            return fallback
        end
        local fv = Vector3.new(v.X, 0, v.Z)
        if fv.Magnitude > 1e-4 then
            return fv.Unit
        end
        return fallback
    end

    local function finite(n)
        return type(n) == "number" and n == n and math.abs(n) < math.huge
    end

    local function finiteVector(v)
        return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
    end

    local function segmentPointDistance(a, b, p)
        local ab = b - a
        local lenSq = ab:Dot(ab)
        if lenSq <= 1e-6 then
            return (p - a).Magnitude, 0
        end
        local t = math.clamp((p - a):Dot(ab) / lenSq, 0, 1)
        local closest = a + ab * t
        return (p - closest).Magnitude, t
    end

    --========================================================================
    -- MODULE: Engine/PhysicsPredictor
    --========================================================================
    LouisHub.Define("Engine/PhysicsPredictor", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local PhysicsPredictor = {}
        PhysicsPredictor.__index = PhysicsPredictor

        function PhysicsPredictor.new(ballBridge, matchBridge)
            return setmetatable({
                _ball = ballBridge,
                _match = matchBridge,
            }, PhysicsPredictor)
        end

        function PhysicsPredictor:SampleTrajectory(state, boundaryWorld, maxSeconds, stepSeconds, maxBounces)
            if not state then
                return nil
            end
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)
            if not physics then
                return nil
            end

            local bw = boundaryWorld or self._ball:GetChargeBoundaryWorld()
            if not bw then
                return nil
            end

            local duration = maxSeconds or 2.0
            local step = stepSeconds or 0.05
            local bounceCap = maxBounces or 2
            local startTime = state.UpdatedAt or state.StartedAt or self._ball:GetServerTime()

            local points = { state.Position }
            local bounces = {}
            local bounceTimesSeen = {}

            local curState = state
            local steps = math.max(1, math.floor(duration / step))
            local scratch = {}

            for i = 1, steps do
                local t = startTime + i * step
                local ok, nextState = pcall(physics.GetStateAtTime, curState, t, bw, scratch)
                if not ok or not nextState then
                    break
                end

                if nextState.BoundaryHits then
                    for _, hit in ipairs(nextState.BoundaryHits) do
                        local hitTime = hit.Time or t
                        local key = math.floor(hitTime * 1000)
                        if not bounceTimesSeen[key] then
                            bounceTimesSeen[key] = true
                            table.insert(bounces, {
                                Position = hit.Position,
                                Normal = hit.Normal,
                                FaceNormal = hit.FaceNormal,
                                Time = hitTime,
                                Velocity = hit.Velocity,
                                Part = hit.Part,
                            })
                        end
                    end
                end

                table.insert(points, nextState.Position)
                curState = nextState

                if #bounces > bounceCap then
                    break
                end
                if nextState.Mode == "Resting" and physics.IsStateSettled then
                    local sOk, settled = pcall(physics.IsStateSettled, nextState, bw)
                    if sOk and settled then
                        break
                    end
                end
            end

            local landing = nil
            local landingMod = GameModules.Get(GameModules.Paths.LandingIndicator)
            if landingMod and type(landingMod.GetLanding) == "function" then
                local lOk, hit = pcall(landingMod.GetLanding, state, bw, startTime)
                if lOk and hit then
                    local effPos = hit.Position
                    if type(landingMod.GetEffectPosition) == "function" then
                        local eOk, ep = pcall(landingMod.GetEffectPosition, state, hit)
                        if eOk and ep then
                            effPos = ep
                        end
                    end
                    landing = {
                        Position = hit.Position,
                        EffectPosition = effPos,
                        Normal = hit.Normal,
                        Time = hit.Time,
                    }
                end
            end

            return {
                Points = points,
                Bounces = bounces,
                Landing = landing,
                StartTime = startTime,
            }
        end

        function PhysicsPredictor:GetGoalCrossing(state, boundaryWorld, goalPart, fromTime, horizonSeconds)
            if not (state and boundaryWorld and goalPart) then
                return nil, nil
            end
            local gkPred = GameModules.Get(GameModules.Paths.GoalkeeperPrediction)
            if gkPred and type(gkPred.GetGoalCrossing) == "function" then
                local ok, pos, hitTime = pcall(gkPred.GetGoalCrossing, state, boundaryWorld, goalPart, fromTime, horizonSeconds or 2.8)
                if ok and pos then
                    return pos, hitTime
                end
            end
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)
            if physics and type(physics.GetFirstBoxEntry) == "function" then
                local ok, pos, hitTime = pcall(physics.GetFirstBoxEntry, state, boundaryWorld, goalPart, fromTime, horizonSeconds or 2.8)
                if ok and pos then
                    return pos, hitTime
                end
            end
            return nil, nil
        end

        function PhysicsPredictor:CreateVirtualState(position, velocity, spin, ownerUserId, teamName)
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)
            local now = self._ball:GetServerTime()
            local radius = (physics and physics.BallRadius) or 1
            local state
            if physics and type(physics.NewState) == "function" then
                state = physics.NewState(position, velocity, radius, now, spin or Vector3.new(0, 0, 0))
            else
                state = {
                    InitialPosition = position,
                    InitialVelocity = velocity,
                    InitialSpin = spin or Vector3.new(0, 0, 0),
                    StartedAt = now,
                    Position = position,
                    Velocity = velocity,
                    Spin = spin or Vector3.new(0, 0, 0),
                    UpdatedAt = now,
                    Radius = radius,
                    Mode = "Airborne",
                }
            end
            state.LastKickerUserId = ownerUserId
            state.LastKickerTeamName = teamName
            return state
        end

        return PhysicsPredictor
    end)

    --========================================================================
    -- MODULE: Engine/GoalTargetSolver (Throttled Anti-GK + Inverse AimRay)
    --========================================================================
    LouisHub.Define("Engine/GoalTargetSolver", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local GoalTargetSolver = {}
        GoalTargetSolver.__index = GoalTargetSolver

        function GoalTargetSolver.new(matchBridge, ballBridge, playerBridge, physicsPredictor)
            return setmetatable({
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _predictor = physicsPredictor,
                _lastSolution = nil,
                _lastSolvedAt = 0,
                _lastSolvedKey = nil,
            }, GoalTargetSolver)
        end

        function GoalTargetSolver:GetGoalMouth(goalPart, fromPos)
            if not (goalPart and fromPos) then
                return nil
            end
            local assist = GameModules.Get(GameModules.Paths.ShotAimAssist)
            if assist and type(assist.GetGoalMouth) == "function" then
                local ok, mouth = pcall(assist.GetGoalMouth, goalPart, fromPos)
                if ok and mouth then
                    return mouth
                end
            end

            local pos = goalPart.Position
            local flat = Vector3.new(fromPos.X - pos.X, 0, fromPos.Z - pos.Z)
            if flat.Magnitude <= 1e-4 then
                return nil
            end
            local forward = flat.Unit
            local lateral = forward:Cross(Vector3.new(0, 1, 0))
            local cf = goalPart.CFrame
            local size = goalPart.Size
            local halfDepth = math.abs(forward:Dot(cf.RightVector)) * size.X * 0.5
                + math.abs(forward:Dot(cf.LookVector)) * size.Z * 0.5
            local halfWidth = math.abs(lateral:Dot(cf.RightVector)) * size.X * 0.5
                + math.abs(lateral:Dot(cf.LookVector)) * size.Z * 0.5

            return {
                Center = pos,
                PlanePosition = pos + forward * halfDepth,
                Forward = forward,
                Lateral = lateral,
                HalfWidth = halfWidth,
                BottomY = pos.Y - size.Y * 0.5,
                TopY = pos.Y + size.Y * 0.5,
            }
        end

        function GoalTargetSolver:GetActiveBarricadeParts()
            local strikes = GameModules.Get(GameModules.Paths.BarricadeStrikes)
            if strikes and type(strikes.GetReplicatedBoundaryParts) == "function" then
                local ok, parts = pcall(strikes.GetReplicatedBoundaryParts)
                if ok and type(parts) == "table" then
                    return parts
                end
            end
            return {}
        end

        function GoalTargetSolver:_findEffectiveEnemyGoalkeeper(mouth, actorsSnapshot)
            if actorsSnapshot and actorsSnapshot.EnemyGoalkeeper then
                return actorsSnapshot.EnemyGoalkeeper
            end
            local bestGk = nil
            local bestDist = 26
            for _, enemy in ipairs((actorsSnapshot and actorsSnapshot.Enemies) or {}) do
                if not enemy.IsRagdolled then
                    local d = (enemy.Position - mouth.Center).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestGk = enemy
                    end
                end
            end
            return bestGk
        end

        function GoalTargetSolver:_buildTargetCandidates(mouth, placement, enemyGk, startPos)
            local radius = self._ball:GetBallRadius()
            local latMargin = radius + 1.05
            local topMargin = radius + 0.85
            local usableHalfW = math.max(0.6, mouth.HalfWidth - latMargin)
            local minY = mouth.BottomY + radius + 0.45
            local maxY = math.max(minY + 0.6, mouth.TopY - topMargin)
            local spanY = maxY - minY
            local highY = minY + spanY * 0.84
            local midHighY = minY + spanY * 0.58
            local dist = (mouth.Center - startPos).Magnitude

            local function makePoint(latFrac, yVal, label)
                local wp = mouth.PlanePosition + mouth.Lateral * (usableHalfW * latFrac)
                return {
                    Position = Vector3.new(wp.X, yVal, wp.Z),
                    LatFrac = latFrac,
                    Label = label,
                }
            end

            if placement == "TopLeft" then
                return { makePoint(-0.92, highY, "TopLeft") }
            elseif placement == "TopRight" then
                return { makePoint(0.92, highY, "TopRight") }
            elseif placement == "BottomLeft" then
                return { makePoint(-0.92, minY, "BottomLeft") }
            elseif placement == "BottomRight" then
                return { makePoint(0.92, minY, "BottomRight") }
            elseif placement == "CenterLow" then
                return { makePoint(0, minY, "CenterLow") }
            elseif placement == "CenterHigh" then
                return { makePoint(0, highY, "CenterHigh") }
            elseif placement == "SmartCorner" then
                local sideSign = 1
                if enemyGk and enemyGk.Position then
                    local gkLat = (enemyGk.Position - mouth.Center):Dot(mouth.Lateral)
                    if math.abs(gkLat) < 0.75 then
                        local latVel = flatVec(enemyGk.Velocity):Dot(mouth.Lateral)
                        sideSign = (latVel >= 0) and -1 or 1
                    else
                        sideSign = (gkLat >= 0) and -1 or 1
                    end
                end
                local ty = (dist <= 22) and minY or highY
                return {
                    makePoint(0.92 * sideSign, ty, "SmartCorner"),
                    makePoint(-0.92 * sideSign, highY, "AltCorner"),
                }
            end

            return {
                makePoint(-0.94, highY, "TopLeft"),
                makePoint(0.94, highY, "TopRight"),
                makePoint(-0.94, midHighY, "MidLeft"),
                makePoint(0.94, midHighY, "MidRight"),
                makePoint(-0.94, minY, "BottomLeft"),
                makePoint(0.94, minY, "BottomRight"),
                makePoint(0, highY, "CenterTop"),
            }
        end

        function GoalTargetSolver:_evaluateGKSaveMargin(crossPos, crossTime, now, mouth, enemyGk)
            if not enemyGk or not enemyGk.Position or enemyGk.IsRagdolled or enemyGk.IsStunned then
                return 30.0
            end
            local flightSec = math.max(0.05, (crossTime or (now + 0.4)) - now)
            local gkVel = flatVec(enemyGk.Velocity)
            local predGkPos = enemyGk.Position + gkVel * math.min(flightSec * 0.55, 0.42)

            local gkLat = (predGkPos - mouth.PlanePosition):Dot(mouth.Lateral)
            local crossLat = (crossPos - mouth.PlanePosition):Dot(mouth.Lateral)
            local latGap = math.abs(crossLat - gkLat)

            local gkDepth = (predGkPos - mouth.PlanePosition):Dot(mouth.Forward)
            local crossHeight = crossPos.Y - predGkPos.Y

            local diveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
            local maxSaveHeight = (diveMod and diveMod.Constants and diveMod.Constants.MaximumSaveHeight) or 9.5

            local gkMoveReach = math.min(flightSec, 0.65) * 22
            local effectiveGap = latGap - (gkMoveReach * 0.45)

            local heightBonus = 0
            if crossHeight > 5.5 then
                heightBonus = (crossHeight - 5.5) * 1.15
            end
            if crossHeight > maxSaveHeight + 2.2 then
                heightBonus = heightBonus + 4.0
            end

            local depthBonus = 0
            if gkDepth > 12 then
                depthBonus = (gkDepth - 12) * 0.35
            end

            local bodyDist = (flatVec(crossPos) - flatVec(predGkPos)).Magnitude
            if bodyDist < 4.5 and crossHeight < 7.0 then
                effectiveGap = effectiveGap - 6.0
            end

            return effectiveGap + heightBonus + depthBonus
        end

        function GoalTargetSolver:CheckTrajectoryObstruction(startPos, virtualState, boundaryWorld, _goalPart, crossingTime, enemies, barricades)
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)
            local startT = virtualState.StartedAt or self._ball:GetServerTime()
            local endT = crossingTime or (startT + 1.4)
            local span = math.clamp(endT - startT, 0.08, 1.8)
            local steps = math.max(4, math.min(12, math.floor(span / 0.08)))
            local scratch = {}

            local prevPos = startPos
            for i = 1, steps do
                local t = startT + (span * i / steps)
                local curPos = prevPos
                if physics and type(physics.GetStateAtTime) == "function" then
                    local ok, st = pcall(physics.GetStateAtTime, virtualState, t, boundaryWorld, scratch)
                    if ok and st and st.Position then
                        curPos = st.Position
                    end
                else
                    curPos = startPos + virtualState.Velocity * (t - startT)
                end

                for _, part in ipairs(barricades or {}) do
                    if part and part.Parent and part:IsA("BasePart") then
                        local localStart = part.CFrame:PointToObjectSpace(prevPos)
                        local localEnd = part.CFrame:PointToObjectSpace(curPos)
                        local d = segmentPointDistance(localStart, localEnd, Vector3.new(0, 0, 0))
                        if d <= part.Size.Magnitude * 0.5 + 0.8 then
                            return true, "Barricade", part.Position
                        end
                    end
                end

                for _, enemy in ipairs(enemies or {}) do
                    if not enemy.IsRagdolled and not enemy.IsGoalkeeper then
                        local d = segmentPointDistance(prevPos, curPos, enemy.Position)
                        if d <= 2.9 then
                            return true, "Defender", enemy.Position
                        end
                    elseif enemy.IsGoalkeeper and not enemy.IsRagdolled then
                        local distToShooter = (enemy.Position - startPos).Magnitude
                        if distToShooter <= 16 then
                            local d = segmentPointDistance(prevPos, curPos, enemy.Position)
                            if d <= 3.1 then
                                return true, "Goalkeeper", enemy.Position
                            end
                        end
                    end
                end

                prevPos = curPos
            end

            return false, nil, nil
        end

        function GoalTargetSolver:GetShotChargeConstants()
            local char = self._player:GetCharacter()
            local shootMod = GameModules.Get(GameModules.Paths.Shoot)
            local powerups = GameModules.Get(GameModules.Paths.KickPowerups)
            local baseKick = (shootMod and shootMod.Constants and shootMod.Constants.Kick) or nil
            if powerups and type(powerups.GetChargeConstants) == "function" and char and baseKick then
                local ok, consts = pcall(powerups.GetChargeConstants, char, baseKick)
                if ok and type(consts) == "table" and consts.MaximumChargeSeconds then
                    return consts
                end
            end
            if type(baseKick) == "table" and baseKick.MaximumChargeSeconds then
                return baseKick
            end
            return {
                MinimumChargeSeconds = 0.08,
                MaximumChargeSeconds = 0.65,
                MinimumReleaseSeconds = 0.08,
            }
        end

        function GoalTargetSolver:EvaluateShotZone(startPos, goalMouth, actorsSnapshot, config)
            local dist = (goalMouth.Center - startPos).Magnitude
            local hardCap = math.min(config.HardCapDistance or 100, 100)
            local minDist = config.MinShootDistance or 16
            local maxDist = math.min(config.MaxShootDistance or 68, hardCap)
            local quickSnapDist = config.QuickSnapDistance or 16
            local powerMul = self._player:GetPowerupMultiplier()

            if dist > hardCap then
                return {
                    InRange = false,
                    Zone = "OutOfRange",
                    Distance = dist,
                    RecommendedMode = "None",
                    Reason = "Beyond 100st cap",
                }
            end

            if config.RangeMode == "Custom" then
                local okRange = dist >= minDist and dist <= maxDist
                return {
                    InRange = okRange,
                    Zone = okRange and "CustomRange" or (dist < minDist and "BelowMin" or "AboveMax"),
                    Distance = dist,
                    RecommendedMode = dist <= quickSnapDist and "QuickSnap" or "Standard",
                    Reason = okRange and "Custom range OK" or "Outside custom range",
                }
            end

            local gk = self:_findEffectiveEnemyGoalkeeper(goalMouth, actorsSnapshot)
            local gkOutOfPosition = false
            if gk and gk.Position then
                local gkLat = math.abs((gk.Position - goalMouth.Center):Dot(goalMouth.Lateral))
                local gkDepth = (gk.Position - goalMouth.PlanePosition):Dot(goalMouth.Forward)
                gkOutOfPosition = (gkLat > goalMouth.HalfWidth * 0.42) or (gkDepth > 13)
            else
                gkOutOfPosition = true
            end

            if dist <= quickSnapDist then
                return {
                    InRange = true,
                    Zone = "QuickSnap",
                    Distance = dist,
                    RecommendedMode = "QuickSnap",
                    Reason = "QuickSnap range",
                }
            elseif dist <= maxDist then
                return {
                    InRange = true,
                    Zone = "SweetSpot",
                    Distance = dist,
                    RecommendedMode = "Optimal",
                    Reason = "Optimal range",
                }
            elseif (powerMul > 1 or gkOutOfPosition) and dist <= hardCap then
                return {
                    InRange = true,
                    Zone = "LongShot",
                    Distance = dist,
                    RecommendedMode = "FullPower",
                    Reason = powerMul > 1 and "Supercharged long shot" or "GK off-line",
                }
            end

            return {
                InRange = false,
                Zone = "TooFarForSmart",
                Distance = dist,
                RecommendedMode = "DribbleCloser",
                Reason = "Move < " .. math.floor(maxDist) .. "st",
            }
        end

        function GoalTargetSolver:_buildSyntheticAimRay(originPos, lookDir, baseRay)
            local dir = lookDir.Unit
            local camCF = CFrame.lookAt(originPos, originPos + dir * 25)
            local fov = (baseRay and baseRay.CameraFieldOfView) or (workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView) or 70
            local vp = (baseRay and baseRay.CameraViewportSize) or (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
            return {
                Origin = originPos,
                Direction = dir,
                CameraCFrame = camCF,
                CameraFieldOfView = fov,
                CameraViewportSize = vp,
                ScreenPosition = Vector2.new(0.5, 0.5),
                IsAirborne = baseRay and baseRay.IsAirborne or nil,
            }
        end

        function GoalTargetSolver:CalibrateAimRayForVelocity(char, chargeSeconds, startPos, reportedVel, boundaryWorld, goalPart, targetPos, curveVal, baseAimRay)
            local cpv = GameModules.Get(GameModules.Paths.ChargePathVelocity)
            local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
            local shootMod = GameModules.Get(GameModules.Paths.Shoot)
            local lp = self._player:GetLocalPlayer()
            local userId = lp and lp.UserId or nil
            local myTeam = self._match:GetLocalTeamName()
            local shotPassType = (cmds and cmds.PassTypes and cmds.PassTypes.Shot) or "Shot"

            local rawDir = (targetPos - startPos)
            if rawDir.Magnitude <= 1e-4 then
                return self:_buildSyntheticAimRay(startPos - Vector3.new(0, 0, -10), Vector3.new(0, 0, -1), baseAimRay), rawDir, nil
            end

            local curCam = workspace.CurrentCamera
            local camDist = curCam and math.clamp((startPos - curCam.CFrame.Position).Magnitude, 10, 26) or 16
            local baseLook = rawDir.Unit

            local yawOffset = 0
            local pitchOffset = -0.05
            local bestRay = nil
            local bestVel = nil
            local bestCross = nil
            local bestErr = math.huge

            local baseFlat = flatUnit(baseLook, Vector3.new(0, 0, -1))
            local basePitch = math.asin(math.clamp(baseLook.Y, -0.95, 0.95))

            for iter = 1, 4 do
                local yawCF = CFrame.fromAxisAngle(Vector3.new(0, 1, 0), yawOffset)
                local horiz = (yawCF * baseFlat).Unit
                local p = math.clamp(basePitch + pitchOffset, -0.55, 0.85)
                local testDir = (horiz * math.cos(p) + Vector3.new(0, math.sin(p), 0)).Unit
                local camOrigin = startPos - testDir * camDist
                local testRay = self:_buildSyntheticAimRay(camOrigin, testDir, baseAimRay)

                local launchVel = nil
                if cpv and type(cpv.GetLaunchVelocity) == "function" then
                    local ok, vel = pcall(
                        cpv.GetLaunchVelocity,
                        char,
                        chargeSeconds,
                        shotPassType,
                        testRay,
                        startPos,
                        reportedVel,
                        horiz,
                        nil,
                        nil,
                        boundaryWorld,
                        0.05,
                        curveVal
                    )
                    if ok and typeof(vel) == "Vector3" then
                        launchVel = vel
                    end
                end

                if not launchVel then
                    break
                end

                local spin = Vector3.new(0, 0, 0)
                if shootMod and type(shootMod.GetSpin) == "function" then
                    local sOk, sp = pcall(shootMod.GetSpin, char, launchVel, reportedVel, curveVal, chargeSeconds)
                    if sOk and typeof(sp) == "Vector3" then
                        spin = sp
                    end
                end

                local vState = self._predictor:CreateVirtualState(startPos, launchVel, spin, userId, myTeam)
                local crossPos, crossTime = self._predictor:GetGoalCrossing(vState, boundaryWorld, goalPart, vState.StartedAt, 2.4)

                if crossPos then
                    local err = (crossPos - targetPos).Magnitude
                    if err < bestErr then
                        bestErr = err
                        bestRay = testRay
                        bestVel = launchVel
                        bestCross = { Position = crossPos, Time = crossTime, Spin = spin, VirtualState = vState }
                    end
                    if err <= 0.45 then
                        break
                    end

                    local toGoal = (targetPos - startPos)
                    local toCross = (crossPos - startPos)
                    local goalFlat = flatUnit(toGoal, horiz)
                    local crossFlat = flatUnit(toCross, horiz)
                    local dYaw = math.atan2(crossFlat:Cross(goalFlat).Y, math.clamp(crossFlat:Dot(goalFlat), -1, 1))
                    local horizDist = math.max(flatVec(toGoal).Magnitude, 1)
                    local dPitch = math.atan2(targetPos.Y - crossPos.Y, horizDist)

                    yawOffset = math.clamp(yawOffset + dYaw * 0.85, -0.7, 0.7)
                    pitchOffset = math.clamp(pitchOffset + dPitch * 0.85, -0.55, 0.55)
                else
                    if iter == 1 then
                        pitchOffset = pitchOffset - 0.08
                    else
                        pitchOffset = pitchOffset - 0.05
                        yawOffset = yawOffset * 0.5
                    end
                end
            end

            return bestRay, bestVel, bestCross
        end

        function GoalTargetSolver:ComputeLaunchVelocity(char, chargeSeconds, targetPos, startPos, reportedVel, boundaryWorld, curve)
            local cpv = GameModules.Get(GameModules.Paths.ChargePathVelocity)
            local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
            local shotPassType = (cmds and cmds.PassTypes and cmds.PassTypes.Shot) or "Shot"
            local aimDir = (targetPos - startPos)
            if aimDir.Magnitude > 1e-4 then
                aimDir = aimDir.Unit
            else
                aimDir = Vector3.new(0, 0, -1)
            end

            if cpv and type(cpv.GetLaunchVelocity) == "function" then
                local ok, vel = pcall(
                    cpv.GetLaunchVelocity,
                    char,
                    chargeSeconds,
                    shotPassType,
                    aimDir,
                    startPos,
                    reportedVel,
                    flatUnit(aimDir),
                    targetPos,
                    nil,
                    boundaryWorld,
                    0.05,
                    curve
                )
                if ok and typeof(vel) == "Vector3" then
                    return vel, aimDir
                end
            end

            return aimDir * 95, aimDir
        end

        function GoalTargetSolver:SolveBestShot(config, actorsSnapshot, opts)
            local nowClock = os.clock()
            local maxAge = (opts and opts.MaxAge) or 0.07
            local force = (opts and opts.Force) == true
            local skipCal = (opts and opts.SkipCalibration) == true

            local solveKey = tostring(config.ShotPlacement) .. "|" .. tostring(config.PowerMode) .. "|" .. tostring(config.AutoCurveBypass)
            if not force and self._lastSolution and self._lastSolvedKey == solveKey and (nowClock - self._lastSolvedAt < maxAge) then
                if skipCal or self._lastSolution.CalibratedAimRay ~= nil then
                    return self._lastSolution
                end
            end

            local char = self._player:GetCharacter()
            local root = self._player:GetRoot()
            if not (char and root) then
                self._lastSolution = nil
                return nil
            end

            local goalParts = self._match:GetOpposingGoalParts()
            local goalPart = goalParts[1]
            if not goalPart then
                self._lastSolution = nil
                return nil
            end

            local carry = GameModules.Get(GameModules.Paths.BallCarry)
            local startPos = self._ball:GetPosition()
            if carry and type(carry.GetLaunchPosition) == "function" then
                local ok, lp = pcall(carry.GetLaunchPosition, char, "Shot")
                if ok and typeof(lp) == "Vector3" then
                    startPos = lp
                end
            end
            if not startPos then
                startPos = root.Position + root.CFrame.LookVector * 2
            end

            local mouth = self:GetGoalMouth(goalPart, startPos)
            if not mouth then
                self._lastSolution = nil
                return nil
            end

            local zoneInfo = self:EvaluateShotZone(startPos, mouth, actorsSnapshot, config)
            local enemyGk = self:_findEffectiveEnemyGoalkeeper(mouth, actorsSnapshot)
            local candidates = self:_buildTargetCandidates(mouth, config.ShotPlacement or "AntiGK", enemyGk, startPos)
            local barricades = self:GetActiveBarricadeParts()

            local chargeConsts = self:GetShotChargeConstants()
            local minC = chargeConsts.MinimumReleaseSeconds or chargeConsts.MinimumChargeSeconds or 0.08
            local maxC = chargeConsts.MaximumChargeSeconds or 0.65

            local chargeSeconds = maxC
            if config.PowerMode == "Manual" then
                local alpha = math.clamp((config.ManualPowerPercent or 96) / 100, 0.05, 1)
                chargeSeconds = minC + (maxC - minC) * alpha
            elseif config.PowerMode == "Adaptive" then
                if zoneInfo.RecommendedMode == "QuickSnap" then
                    chargeSeconds = minC + (maxC - minC) * 0.42
                elseif zoneInfo.Distance <= 32 then
                    chargeSeconds = minC + (maxC - minC) * 0.78
                else
                    chargeSeconds = maxC
                end
            end

            local boundaryWorld = self._ball:GetChargeBoundaryWorld()
            local reportedVel = self._player:GetFlatVelocity()
            local curvedEnabled = GameModules.Get(GameModules.Paths.CurvedKicks)
            local canCurve = curvedEnabled and type(curvedEnabled.IsEnabled) == "function" and curvedEnabled.IsEnabled()

            local curveList = { 0 }
            if canCurve and config.AutoCurveBypass then
                curveList = { 0, -0.55, 0.55, -0.95, 0.95 }
            end

            local shootMod = GameModules.Get(GameModules.Paths.Shoot)
            local lp = self._player:GetLocalPlayer()
            local userId = lp and lp.UserId or nil
            local myTeam = self._match:GetLocalTeamName()
            local now = self._ball:GetServerTime()
            local baseAimRay = self._player:GetReticleAimRay()

            local bestSolution = nil
            local bestScore = -math.huge

            for _, cand in ipairs(candidates) do
                for _, curveVal in ipairs(curveList) do
                    local launchVel, aimDir = self:ComputeLaunchVelocity(char, chargeSeconds, cand.Position, startPos, reportedVel, boundaryWorld, curveVal)
                    local spin = Vector3.new(0, 0, 0)
                    if shootMod and type(shootMod.GetSpin) == "function" then
                        local sOk, sp = pcall(shootMod.GetSpin, char, launchVel, reportedVel, curveVal, chargeSeconds)
                        if sOk and typeof(sp) == "Vector3" then
                            spin = sp
                        end
                    end

                    local virtualState = self._predictor:CreateVirtualState(startPos, launchVel, spin, userId, myTeam)
                    local crossPos, crossTime = self._predictor:GetGoalCrossing(virtualState, boundaryWorld, goalPart, virtualState.StartedAt, 2.5)

                    if crossPos then
                        local blocked, blockKind = self:CheckTrajectoryObstruction(
                            startPos,
                            virtualState,
                            boundaryWorld,
                            goalPart,
                            crossTime,
                            actorsSnapshot.Enemies,
                            barricades
                        )

                        local gkMargin = self:_evaluateGKSaveMargin(crossPos, crossTime, now, mouth, enemyGk)
                        local score = gkMargin
                        if blocked then
                            score = score - (blockKind == "Barricade" and 60 or 45)
                        end
                        if curveVal == 0 then
                            score = score + 0.6
                        end

                        if score > bestScore then
                            bestScore = score
                            bestSolution = {
                                GoalPart = goalPart,
                                GoalMouth = mouth,
                                TargetPosition = cand.Position,
                                TargetLabel = cand.Label,
                                LaunchPosition = startPos,
                                AimDirection = aimDir,
                                LaunchVelocity = launchVel,
                                Spin = spin,
                                Curve = curveVal,
                                ChargeSeconds = chargeSeconds,
                                MaxChargeSeconds = maxC,
                                PowerAlpha = clamp01((chargeSeconds - minC) / math.max(maxC - minC, 0.01)),
                                CrossingPosition = crossPos,
                                CrossingTime = crossTime,
                                Zone = zoneInfo,
                                Blocked = blocked,
                                BlockKind = blockKind,
                                GKSaveMargin = gkMargin,
                                IsGKReachable = (enemyGk ~= nil) and (gkMargin < (config.AntiGKMinMarginStuds or 5.5)),
                                VirtualState = virtualState,
                                CalibratedAimRay = nil,
                            }
                        end
                    end
                end
            end

            if bestSolution then
                if not skipCal then
                    local calRay, calVel, calCross = self:CalibrateAimRayForVelocity(
                        char,
                        bestSolution.ChargeSeconds,
                        startPos,
                        reportedVel,
                        boundaryWorld,
                        goalPart,
                        bestSolution.TargetPosition,
                        bestSolution.Curve,
                        baseAimRay
                    )
                    if calRay then
                        bestSolution.CalibratedAimRay = calRay
                        if calVel then
                            bestSolution.LaunchVelocity = calVel
                        end
                        if calCross then
                            bestSolution.CrossingPosition = calCross.Position
                            bestSolution.CrossingTime = calCross.Time
                            bestSolution.Spin = calCross.Spin
                            bestSolution.VirtualState = calCross.VirtualState
                        end
                    else
                        bestSolution.CalibratedAimRay = self:_buildSyntheticAimRay(
                            startPos - bestSolution.AimDirection * 14,
                            bestSolution.AimDirection,
                            baseAimRay
                        )
                    end
                end
            else
                local fallbackPos = candidates[1] and candidates[1].Position or mouth.Center
                local fallbackVel, fallbackAim = self:ComputeLaunchVelocity(char, chargeSeconds, fallbackPos, startPos, reportedVel, boundaryWorld, 0)
                bestSolution = {
                    GoalPart = goalPart,
                    GoalMouth = mouth,
                    TargetPosition = fallbackPos,
                    TargetLabel = "Fallback",
                    LaunchPosition = startPos,
                    AimDirection = fallbackAim,
                    LaunchVelocity = fallbackVel,
                    Spin = Vector3.new(0, 0, 0),
                    Curve = 0,
                    ChargeSeconds = chargeSeconds,
                    MaxChargeSeconds = maxC,
                    PowerAlpha = clamp01((chargeSeconds - minC) / math.max(maxC - minC, 0.01)),
                    CrossingPosition = nil,
                    CrossingTime = nil,
                    Zone = zoneInfo,
                    Blocked = true,
                    BlockKind = "NoPath",
                    GKSaveMargin = 0,
                    IsGKReachable = true,
                    VirtualState = nil,
                    CalibratedAimRay = skipCal and nil or self:_buildSyntheticAimRay(startPos - fallbackAim * 14, fallbackAim, baseAimRay),
                }
            end

            self._lastSolution = bestSolution
            self._lastSolvedAt = nowClock
            self._lastSolvedKey = solveKey
            return bestSolution
        end

        function GoalTargetSolver:GetLastSolution()
            return self._lastSolution
        end

        return GoalTargetSolver
    end)

    --========================================================================
    -- MODULE: Engine/VolleyAnalyzer
    --========================================================================
    LouisHub.Define("Engine/VolleyAnalyzer", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local VolleyAnalyzer = {}
        VolleyAnalyzer.__index = VolleyAnalyzer

        function VolleyAnalyzer.new(ballBridge, playerBridge, matchBridge)
            return setmetatable({
                _ball = ballBridge,
                _player = playerBridge,
                _match = matchBridge,
                _lastEval = nil,
            }, VolleyAnalyzer)
        end

        function VolleyAnalyzer:Evaluate(config)
            local char = self._player:GetCharacter()
            local hum = self._player:GetHumanoid()
            local lp = self._player:GetLocalPlayer()
            if not (char and hum and lp) then
                self._lastEval = nil
                return nil
            end

            if self._match:IsGoalkeeper() then
                self._lastEval = nil
                return nil
            end

            local ballSnap = self._ball:GetSnapshot()
            if ballSnap.IsLocalOwner then
                self._lastEval = nil
                return nil
            end

            local vo = GameModules.Get(GameModules.Paths.ClientVolleyOpportunity)
            local bicycleMod = GameModules.Get(GameModules.Paths.BicycleKick)
            local headbuttMod = GameModules.Get(GameModules.Paths.Headbutt)

            local eval = nil
            if vo and type(vo.GetEvaluation) == "function" then
                local ok, res = pcall(vo.GetEvaluation, char)
                if ok then
                    eval = res
                end
            end

            local isLockedByMe = false
            if vo and type(vo.IsLockedBy) == "function" then
                local ok, locked = pcall(vo.IsLockedBy, lp)
                if ok then
                    isLockedByMe = locked == true
                end
            end

            if not eval and not isLockedByMe then
                self._lastEval = nil
                return nil
            end

            local ballGrounded = false
            if eval then
                ballGrounded = eval.BallGrounded == true
            elseif vo and type(vo.IsVolleyBallGrounded) == "function" then
                local ok, g = pcall(vo.IsVolleyBallGrounded, char)
                if ok then
                    ballGrounded = g == true
                end
            end

            local isLanded = self._player:IsLanded()
            local canBicycle = false
            if bicycleMod and type(bicycleMod.CanBicycleKick) == "function" then
                local ok, cb = pcall(bicycleMod.CanBicycleKick, char, hum)
                if ok then
                    canBicycle = cb == true
                end
            end

            local canHeadbutt = false
            if headbuttMod and headbuttMod.Enabled ~= false and type(headbuttMod.CanHeadbutt) == "function" then
                local ok, ch = pcall(headbuttMod.CanHeadbutt, char, not isLanded)
                if ok then
                    canHeadbutt = ch == true
                end
            end

            local isOwnFlickReady = false
            if ballSnap.State then
                local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
                local rfKind = cmds and cmds.KickKinds and cmds.KickKinds.RainbowFlick or "RainbowFlick"
                if ballSnap.State.LastKickerUserId == lp.UserId and ballSnap.State.LastKickKind == rfKind then
                    isOwnFlickReady = ballSnap.Velocity.Y < 0
                end
            end

            local approachSec = eval and eval.ApproachSeconds or 0
            local carryApproachSec = eval and eval.CarryApproachSeconds or approachSec
            local predictedArrival = nil
            if vo and type(vo.GetPredictedArrivalTime) == "function" and eval then
                local ok, t = pcall(vo.GetPredictedArrivalTime, eval)
                if ok then
                    predictedArrival = t
                end
            end

            local claim = nil
            if vo and type(vo.GetClaim) == "function" then
                local ok, c = pcall(vo.GetClaim, char)
                if ok then
                    claim = c
                end
            end

            local recommended = "GroundVolley"
            if not ballGrounded then
                if canBicycle and config.AllowBicycleShot then
                    recommended = "BicycleShot"
                elseif canHeadbutt and config.AllowHeadbutt then
                    recommended = "Headbutt"
                elseif isLanded and config.AllowBicycleShot and config.AutoJumpForBicycle and approachSec >= 0.08 and approachSec <= 0.45 then
                    recommended = "JumpForBicycle"
                else
                    recommended = "AirVolley"
                end
            else
                recommended = "GroundVolley"
            end

            local result = {
                IsAvailable = true,
                IsLockedByMe = isLockedByMe,
                BallGrounded = ballGrounded,
                IsLanded = isLanded,
                CanBicycle = canBicycle,
                CanHeadbutt = canHeadbutt,
                IsOwnFlickReady = isOwnFlickReady,
                ApproachSeconds = approachSec,
                CarryApproachSeconds = carryApproachSec,
                MissAngleDegrees = eval and eval.MissAngleDegrees or 0,
                PredictedArrivalTime = predictedArrival,
                Claim = claim,
                RecommendedAction = recommended,
            }
            self._lastEval = result
            return result
        end

        function VolleyAnalyzer:GetLastEvaluation()
            return self._lastEval
        end

        return VolleyAnalyzer
    end)

    --========================================================================
    -- MODULE: Engine/PassLaneAnalyzer
    --========================================================================
    LouisHub.Define("Engine/PassLaneAnalyzer", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local PassLaneAnalyzer = {}
        PassLaneAnalyzer.__index = PassLaneAnalyzer

        function PassLaneAnalyzer.new(playerBridge, matchBridge, goalTargetSolver)
            return setmetatable({
                _player = playerBridge,
                _match = matchBridge,
                _goalSolver = goalTargetSolver,
                _lastCandidates = {},
            }, PassLaneAnalyzer)
        end

        function PassLaneAnalyzer:Evaluate(actorsSnapshot)
            local root = self._player:GetRoot()
            local cam = workspace.CurrentCamera
            if not (root and cam) then
                clearTable(self._lastCandidates)
                return nil, self._lastCandidates
            end

            local myPos = root.Position
            local camLook = flatUnit(cam.CFrame.LookVector, Vector3.new(0, 0, -1))
            local oppGoals = self._match:GetOpposingGoalParts()
            local oppGoalPos = oppGoals[1] and oppGoals[1].Position or nil
            local barricades = self._goalSolver:GetActiveBarricadeParts()

            local assistedPass = GameModules.Get(GameModules.Paths.AssistedPass)
            local maxDist = (assistedPass and assistedPass.Constants and assistedPass.Constants.MaximumTargetDistance) or 140

            local scored = {}
            for _, mate in ipairs(actorsSnapshot.Teammates or {}) do
                if not mate.IsRagdolled then
                    local toMate = mate.Position - myPos
                    local dist = toMate.Magnitude
                    if dist > 2 and dist <= maxDist then
                        local dir = toMate.Unit
                        local aimAlign = math.clamp((camLook:Dot(flatUnit(dir, camLook)) + 1) * 0.5, 0, 1)

                        local blocked = false
                        local blockKind = nil
                        for _, part in ipairs(barricades) do
                            if part and part.Parent and part:IsA("BasePart") then
                                local d = segmentPointDistance(
                                    part.CFrame:PointToObjectSpace(myPos),
                                    part.CFrame:PointToObjectSpace(mate.Position),
                                    Vector3.new(0, 0, 0)
                                )
                                if d <= part.Size.Magnitude * 0.5 + 0.8 then
                                    blocked = true
                                    blockKind = "Barricade"
                                    break
                                end
                            end
                        end
                        if not blocked then
                            for _, enemy in ipairs(actorsSnapshot.Enemies or {}) do
                                if not enemy.IsRagdolled then
                                    local d, t = segmentPointDistance(myPos, mate.Position, enemy.Position)
                                    if d <= 2.9 and t > 0.04 and t < 0.96 then
                                        blocked = true
                                        blockKind = "Defender"
                                        break
                                    end
                                end
                            end
                        end

                        local progressScore = 0.5
                        if oppGoalPos then
                            local myGoalDist = (oppGoalPos - myPos).Magnitude
                            local mateGoalDist = (oppGoalPos - mate.Position).Magnitude
                            progressScore = math.clamp((myGoalDist - mateGoalDist) / 60 + 0.5, 0, 1)
                        end

                        local distScore = 1 - math.clamp(dist / maxDist, 0, 1)
                        local laneScore = blocked and 0.15 or 1.0
                        local totalScore = (aimAlign * 0.35 + progressScore * 0.25 + distScore * 0.15 + laneScore * 0.25)

                        table.insert(scored, {
                            Actor = mate.Actor,
                            Character = mate.Character,
                            UserId = mate.UserId,
                            DisplayName = mate.DisplayName,
                            Position = mate.Position,
                            Distance = dist,
                            IsBlocked = blocked,
                            BlockKind = blockKind,
                            RecommendedPassType = (blocked and dist > 22) and "LobPass" or "LowPass",
                            Score = totalScore,
                        })
                    end
                end
            end

            table.sort(scored, function(a, b)
                return a.Score > b.Score
            end)

            self._lastCandidates = scored
            return scored[1], scored
        end

        function PassLaneAnalyzer:GetLastCandidates()
            return self._lastCandidates
        end

        return PassLaneAnalyzer
    end)

    --========================================================================
    -- MODULE: Engine/TackleAnalyzer (Off-Ball Reach Limits)
    --========================================================================
    LouisHub.Define("Engine/TackleAnalyzer", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local TackleAnalyzer = {}
        TackleAnalyzer.__index = TackleAnalyzer

        function TackleAnalyzer.new(playerBridge, ballBridge, matchBridge)
            return setmetatable({
                _player = playerBridge,
                _ball = ballBridge,
                _match = matchBridge,
            }, TackleAnalyzer)
        end

        function TackleAnalyzer:GetReachLimits()
            local st = GameModules.Get(GameModules.Paths.SlideTackle)
            local minR = (st and st.Constants and st.Constants.TargetReachMinimumStuds) or 4
            local maxR = (st and st.Constants and st.Constants.TargetReachMaximumStuds) or 16
            return minR, maxR
        end

        function TackleAnalyzer:EvaluateOffBallTackleTarget(actorsSnapshot)
            if self._ball:IsLocalOwner() then
                return nil
            end
            local root = self._player:GetRoot()
            if not root then
                return nil
            end

            local minReach, maxReach = self:GetReachLimits()
            local ownerId = self._ball:GetOwnerUserId()
            local targetPos = nil
            local targetKind = nil

            if ownerId then
                for _, enemy in ipairs((actorsSnapshot and actorsSnapshot.Enemies) or {}) do
                    if enemy.UserId == ownerId and not enemy.IsRagdolled then
                        targetPos = enemy.Position + flatVec(enemy.Velocity) * 0.15
                        targetKind = "EnemyCarrier"
                        break
                    end
                end
            else
                local ballPos = self._ball:GetPosition()
                if ballPos then
                    targetPos = ballPos
                    targetKind = "LooseBall"
                end
            end

            if not targetPos then
                return {
                    InReach = false,
                    MinReach = minReach,
                    MaxReach = maxReach,
                    Distance = math.huge,
                }
            end

            local dist = flatVec(targetPos - root.Position).Magnitude
            return {
                InReach = dist <= maxReach,
                IsOptimalZone = dist >= minReach and dist <= maxReach,
                Distance = dist,
                MinReach = minReach,
                MaxReach = maxReach,
                TargetPosition = targetPos,
                TargetKind = targetKind,
            }
        end

        return TackleAnalyzer
    end)

    --========================================================================
    -- MODULE: Engine/GoalkeeperAnalyzer (PreShot Threat & Clear Guard Telemetry)
    --========================================================================
    LouisHub.Define("Engine/GoalkeeperAnalyzer", function(Require)
        local Janitor = Require("Core/Janitor")
        local GameModules = Require("Bridge/GameModules")

        local GoalkeeperAnalyzer = {}
        GoalkeeperAnalyzer.__index = GoalkeeperAnalyzer

        function GoalkeeperAnalyzer.new(matchBridge, ballBridge, playerBridge, physicsPredictor)
            return setmetatable({
                _janitor = Janitor.new(),
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _predictor = physicsPredictor,
                _activeCharges = {},
                _ownedSince = nil,
                _lastAnalysis = nil,
            }, GoalkeeperAnalyzer)
        end

        function GoalkeeperAnalyzer:Start()
            self._janitor:Add(self._ball.PresentationEvent:Connect(function(evt)
                local et = evt.EventType
                local uid = evt.UserId
                if type(uid) ~= "number" then
                    return
                end
                if et == "KickChargeStarted" or et == "KickChargeUpdated" then
                    self._activeCharges[uid] = {
                        UserId = uid,
                        PassType = evt.PassType,
                        AimDirection = evt.AimDirection,
                        ChargeSeconds = evt.ChargeSeconds or 0,
                        KickDirection = evt.KickDirection,
                        Curve = evt.Curve,
                        TargetPosition = evt.TargetPosition,
                        IsBicycleKick = evt.IsBicycleKick,
                        ExtraData = evt.ExtraData,
                        StartedAt = evt.StartedAt or self._ball:GetServerTime(),
                        UpdatedAt = os.clock(),
                    }
                elseif et == "KickChargeCanceled" or et == "KickReleased" then
                    self._activeCharges[uid] = nil
                end
            end))
        end

        function GoalkeeperAnalyzer:_evaluatePreShotThreat(defendedGoal, boundaryWorld)
            local now = os.clock()
            local myTeam = self._match:GetLocalTeamName()
            local gkPred = GameModules.Get(GameModules.Paths.GoalkeeperPrediction)
            local actorsMod = GameModules.Get(GameModules.Paths.Actors)
            local serverNow = self._ball:GetServerTime()

            local bestThreat = nil
            for uid, charge in pairs(self._activeCharges) do
                if now - charge.UpdatedAt > 2.4 then
                    self._activeCharges[uid] = nil
                else
                    local actor = actorsMod and actorsMod.GetByUserId and actorsMod.GetByUserId(uid) or nil
                    local actorTeam = actor and self._match:GetActorTeamName(actor) or nil
                    if actor and (not myTeam or actorTeam ~= myTeam) then
                        local shotState = nil
                        if gkPred and type(gkPred.GetActorShotState) == "function" then
                            local liveCharge = charge.ChargeSeconds or 0
                            if charge.StartedAt then
                                liveCharge = math.max(liveCharge, serverNow - charge.StartedAt)
                            end
                            local cmd = {
                                Kind = "Kick",
                                PassType = charge.PassType,
                                AimDirection = charge.AimDirection,
                                KickDirection = charge.KickDirection,
                                TargetPosition = charge.TargetPosition,
                                ChargeSeconds = liveCharge,
                                Curve = charge.Curve,
                                IsBicycleKick = charge.IsBicycleKick,
                            }
                            local ok, st = pcall(gkPred.GetActorShotState, actor, cmd, nil, boundaryWorld)
                            if ok and st then
                                shotState = st
                            end
                        end

                        if shotState and shotState.Position and shotState.Velocity then
                            local vState = self._predictor:CreateVirtualState(shotState.Position, shotState.Velocity, shotState.Spin, uid, actorTeam)
                            local crossPos, crossTime = self._predictor:GetGoalCrossing(vState, boundaryWorld, defendedGoal, serverNow, 2.2)
                            if crossPos then
                                local eta = math.max(0, (crossTime or serverNow) - serverNow)
                                if not bestThreat or eta < bestThreat.ETA then
                                    bestThreat = {
                                        UserId = uid,
                                        CrossingPosition = crossPos,
                                        ETA = eta,
                                        ShotSpeed = shotState.Velocity.Magnitude,
                                    }
                                end
                            end
                        end
                    end
                end
            end

            return bestThreat
        end

        function GoalkeeperAnalyzer:EvaluateTelemetry(config, dmcInfo)
            if not self._match:IsGoalkeeper() then
                self._ownedSince = nil
                self._lastAnalysis = nil
                return nil
            end

            local root = self._player:GetRoot()
            local defendedGoal = self._match:GetDefendedGoalPart()
            if not (root and defendedGoal) then
                return nil
            end

            local ballSnap = self._ball:GetSnapshot()
            local actorsSnapshot = self._player:GetAllActorsSnapshot()
            local boundaryWorld = ballSnap.BoundaryWorld or self._ball:GetChargeBoundaryWorld()
            local now = os.clock()

            if ballSnap.IsLocalOwner then
                if not self._ownedSince then
                    self._ownedSince = now
                end
            else
                self._ownedSince = nil
            end

            local gkActions = GameModules.Get(GameModules.Paths.GoalkeeperActions)
            local forcedClearMax = (gkActions and gkActions.Constants and gkActions.Constants.ForcedClearHoldSeconds) or 5.0
            local ownedElapsed = self._ownedSince and (now - self._ownedSince) or 0

            local bestPassOut = nil
            if ballSnap.IsLocalOwner then
                local bestScore = -math.huge
                for _, mate in ipairs(actorsSnapshot.Teammates or {}) do
                    if not mate.IsRagdolled then
                        local d = (mate.Position - root.Position).Magnitude
                        if d > 6 and d <= 125 then
                            local score = d * 0.4
                            for _, enemy in ipairs(actorsSnapshot.Enemies or {}) do
                                local ed = (enemy.Position - mate.Position).Magnitude
                                if ed < 14 then
                                    score = score - (14 - ed) * 3
                                end
                            end
                            if score > bestScore then
                                bestScore = score
                                bestPassOut = mate
                            end
                        end
                    end
                end
            end

            local preShotThreat = nil
            if config.PreShotThreatAlert and boundaryWorld then
                preShotThreat = self:_evaluatePreShotThreat(defendedGoal, boundaryWorld)
            end

            local incomingThreat = nil
            if dmcInfo and dmcInfo.GoalPosition and dmcInfo.ETA then
                incomingThreat = {
                    CrossingPosition = dmcInfo.GoalPosition,
                    ETA = dmcInfo.ETA,
                    Speed = ballSnap.Speed,
                }
            end

            local result = {
                DefendedGoal = defendedGoal,
                OwnedElapsed = ownedElapsed,
                ForcedClearMax = forcedClearMax,
                BestPassOut = bestPassOut,
                PreShotThreat = preShotThreat,
                IncomingThreat = incomingThreat,
                DiveAdvice = dmcInfo and dmcInfo.DiveAdvice or nil,
            }
            self._lastAnalysis = result
            return result
        end

        function GoalkeeperAnalyzer:GetLastAnalysis()
            return self._lastAnalysis
        end

        function GoalkeeperAnalyzer:Destroy()
            clearTable(self._activeCharges)
            self._janitor:Destroy()
        end

        return GoalkeeperAnalyzer
    end)

    --========================================================================
    -- MODULE: Engine/DmcGoalkeeperEngine (100% Ported Dmc GK Suite)
    -- Includes: Swept 3D Contact Validation, KeeperTiming, HighBallJumps,
    -- JumpThenDive, BackwardRecovery, CloseRangeRush, PreShotCoverage,
    -- PositionAssist, LockMovement Leases, Catch/Reject Remote Handling
    --========================================================================
    LouisHub.Define("Engine/DmcGoalkeeperEngine", function(Require)
        local Janitor = Require("Core/Janitor")
        local GameModules = Require("Bridge/GameModules")

        local DmcGoalkeeperEngine = {}
        DmcGoalkeeperEngine.__index = DmcGoalkeeperEngine

        local function unitVec(v, fallback)
            v = flatVec(v)
            return v.Magnitude > 0.0001 and v.Unit or (fallback or Vector3.new(0, 0, -1))
        end

        function DmcGoalkeeperEngine.new(store, playerBridge, matchBridge)
            local lp = Players and Players.LocalPlayer or nil
            local self = setmetatable({
                _janitor = Janitor.new(),
                _store = store,
                _player = playerBridge,
                _match = matchBridge,
                _localPlayer = lp,
                _M = nil,
                _remotesReady = false,
                _isUiBusyFn = nil,
                _Config = {
                    Enabled = false,
                    PositionAssist = true,
                    PreShotCoverage = true,
                    CoverageRange = 65,
                    CoverageMinimumDepth = 3,
                    CoverageLeadSeconds = 0.10,
                    CoverageMaximumLead = 2,
                    CoverageStartRadius = 0.90,
                    CoverageStopRadius = 0.45,
                    CoverageUpdateHz = 20,
                    UrgentShotSeconds = 0.55,
                    PositionMode = "THREATS",
                    RespectManualMovement = true,
                    HighBallJumps = true,
                    JumpThenDive = true,
                    DiveFilter = "SMART",
                    BackwardRecovery = true,
                    CloseRangeRush = true,
                    PlannerHz = 12,
                    CloseShotPlannerHz = 30,
                    SampleStep = 0.01,
                    PredictionHorizon = 1.10,
                    GoalMarginSeconds = 0.045,
                    JumpQueueEstimate = 0.05,
                    JumpQueueTimeout = 0.45,
                    JumpDiveMinimumAge = 0.07,
                    JumpRetrySeconds = 0.65,
                    HomeDepth = 8,
                    HomeRadius = 2.5,
                    PositionDeadzone = 0.65,
                    SafeLateralReach = 14,
                    PositionResponseSeconds = 0.14,
                    PositionStartDeadzone = 1.15,
                    HomeStopRadius = 1.25,
                    TargetChangeDeadzone = 0.20,
                    TargetResponseSeconds = 0.16,
                    ManualReleaseGrace = 0.18,
                    CachedFrameMaxAge = 0.12,
                    MissingStateDisplayDelay = 0.40,
                    UIStatusDebounce = 0.18,
                    UIEventHoldSeconds = 0.50,
                    MaxFinalCandidates = 14,
                    RuntimeErrorRetrySeconds = 0.25,
                    RuntimeErrorLimit = 3,
                    Debug = false,
                },
                _Stats = {
                    Requests = 0,
                    JumpRequests = 0,
                    DiveRequests = 0,
                    RushRequests = 0,
                    FlightsActedOn = 0,
                    CatchesObserved = 0,
                    ActionMatches = 0,
                    Rejected = 0,
                },
                _S = {
                    alive = true,
                    status = "OFF",
                    detail = "",
                    nextActionAt = 0,
                    nextJumpAt = 0,
                    nextPlanAt = 0,
                    queueEstimate = 0.05,
                    jump = nil,
                    controller = nil,
                    ownedMove = nil,
                    moveCharacter = nil,
                    lastChar = nil,
                    lastFrame = nil,
                    pending = nil,
                    lastWarning = {},
                    catches = {},
                    coverageFrame = nil,
                    coverageNextAt = 0,
                    coverageWrites = 0,
                    plannerMilliseconds = 0,
                    immediatePlansChecked = 0,
                    delayedPlansChecked = 0,
                    lastPlanReason = "NONE",
                    loopBusy = false,
                    runtimeFailures = 0,
                    runtimeRetryAt = 0,
                    runtimeError = nil,
                    countedFlights = {},
                    wasKeeper = false,
                    manualActionUntil = 0,
                    motionLease = nil,
                    nextLeaseId = 0,
                    retiredLocks = {},
                    retiredMotions = {},
                    jumpBlockOwned = false,
                    ownLockAcquires = 0,
                    ownLockReleases = 0,
                    goalBasis = setmetatable({}, { __mode = "k" }),
                    stick = Vector2.zero,
                    touches = {},
                    focused = true,
                    allowPositioning = false,
                    positionActive = false,
                    positionTarget = nil,
                    positionKey = nil,
                    positionChangedAt = 0,
                    manualUntil = 0,
                    positionWrites = 0,
                    releaseWrites = 0,
                    releaseReasons = {},
                    lastReleaseReason = "NONE",
                    holdStops = 0,
                    holdRechecks = 0,
                    holdRecheckMisses = 0,
                    followupBlocks = 0,
                    lastFollowupBlock = nil,
                    ballPhase = "STARTING",
                    ballInfo = "",
                    ballSignature = nil,
                    missingSince = nil,
                    currentContext = nil,
                    observedBallId = nil,
                    displayName = "OFF",
                    displayDetail = "",
                    displayUntil = 0,
                    displayCandidate = nil,
                    displayCandidateSince = 0,
                    keeperWait = nil,
                    keeperContact = nil,
                    keeperWaits = 0,
                    keeperTimingErrors = 0,
                    keeperTimingError = nil,
                    lastAdvice = nil,
                    transportError = nil,
                    moveLock = "LouisHub.AutoGK." .. tostring(math.floor(os.clock() * 1000000)),
                },
                _Rush = {
                    Range = 12,
                    GoalDepth = 28,
                    ContactHorizon = 0.30,
                    ScanInterval = 0.05,
                    ConfirmSeconds = 0.05,
                    nextScan = 0,
                    candidate = nil,
                    candidateSince = 0,
                    lastSeenAt = 0,
                },
            }, DmcGoalkeeperEngine)

            self:_bindInputsAndStore()
            self:_resolveModules()
            self:_bindRemotes()
            self:SyncFromStore()
            return self
        end

        function DmcGoalkeeperEngine:SetUiBusyChecker(fn)
            self._isUiBusyFn = fn
        end

        function DmcGoalkeeperEngine:_isUiBusy()
            if type(self._isUiBusyFn) == "function" then
                local ok, res = pcall(self._isUiBusyFn)
                if ok and res == true then
                    return true
                end
            end
            return false
        end

        function DmcGoalkeeperEngine:_resolveModules()
            if self._M then
                return self._M
            end
            local P = GameModules.Paths
            local M = {
                Dive = GameModules.Get(P.GoalkeeperDive),
                Assist = GameModules.Get(P.GoalkeeperDiveAssist),
                Actions = GameModules.Get(P.ActionCommands),
                Protocol = GameModules.Get(P.ActionRemoteProtocol),
                Locks = GameModules.Get(P.ActionLocks),
                Contacts = GameModules.Get(P.GoalkeeperActions),
                Physics = GameModules.Get(P.BallPhysics),
                Hitboxes = GameModules.Get(P.HitboxSettings),
                Prediction = GameModules.Get(P.GoalkeeperPrediction),
                Match = GameModules.Get(P.MatchSettings),
                Controllers = GameModules.Get(P.CharacterControllers),
                Grounding = GameModules.Get(P.Grounding),
                Ragdoll = GameModules.Get(P.Ragdoll),
                Renderer = GameModules.Get(P.ClientBallRenderer),
                Teams = GameModules.Get(P.ClientActorTeams),
                Practice = GameModules.Get(P.ClientPracticeSession),
                Movement = GameModules.Get(P.ClientMovement),
                Presentation = GameModules.Get(P.ClientGoalkeeperDivePresentation),
                Slide = GameModules.Get(P.ClientSlideTackle),
                Dodge = GameModules.Get(P.ClientDodge),
                Freeze = GameModules.Get(P.ClientKickoffFreeze),
                Replay = GameModules.Get(P.ClientGoalReplay),
                Clock = GameModules.Get(P.ClientMotionSmoothing),
                Keybinds = GameModules.Get(P.Keybinds),
                Role = GameModules.Get(P.ClientGoalkeeperRole),
                Actors = GameModules.Get(P.Actors),
                Motion = GameModules.Get(P.CharacterMotion),
            }

            if M.Dive and M.Assist and M.Actions and M.Protocol and M.Locks and M.Contacts
                and M.Physics and M.Hitboxes and M.Prediction and M.Match and M.Controllers
                and M.Grounding and M.Ragdoll and M.Renderer and M.Teams and M.Movement
                and M.Clock and M.Role and M.Actors and M.Motion then
                self._M = M
                return M
            end
            return nil
        end

        function DmcGoalkeeperEngine:_bindInputsAndStore()
            self._janitor:Connect(UserInputService.InputChanged, function(input)
                if input.KeyCode == Enum.KeyCode.Thumbstick1 then
                    self._S.stick = Vector2.new(input.Position.X, input.Position.Y)
                end
            end, "DmcGK_Thumb")

            self._janitor:Connect(UserInputService.InputBegan, function(input, processed)
                if input.UserInputType == Enum.UserInputType.Touch then
                    self._S.touches[input] = true
                end
                if not self._S.alive or processed or not self._S.wasKeeper then
                    return
                end
                local M = self._M
                if not (M and M.Keybinds and type(M.Keybinds.Matches) == "function") then
                    return
                end
                for _, name in ipairs({ "Dive", "Tackle", "Dribble", "Jump", "RainbowFlick" }) do
                    local ok, matched = pcall(M.Keybinds.Matches, name, input)
                    if ok and matched then
                        self._S.manualActionUntil = os.clock() + 0.30
                        self._S.allowPositioning = false
                        self:_releaseMove(false)
                        return
                    end
                end
            end, "DmcGK_InputBegan")

            self._janitor:Connect(UserInputService.InputEnded, function(input)
                self._S.touches[input] = nil
                if input.KeyCode == Enum.KeyCode.Thumbstick1 then
                    self._S.stick = Vector2.zero
                end
            end, "DmcGK_InputEnded")

            self._janitor:Connect(UserInputService.WindowFocusReleased, function()
                self._S.focused = false
                self._S.stick = Vector2.zero
                clearTable(self._S.touches)
            end, "DmcGK_FocusLost")

            self._janitor:Connect(UserInputService.WindowFocused, function()
                self._S.focused = true
                self._S.manualUntil = os.clock() + self._Config.ManualReleaseGrace
                self._S.nextPlanAt = 0
            end, "DmcGK_FocusGain")

            local keys = {
                "Goalkeeper.AutoDive",
                "Goalkeeper.CloseRangeRush",
                "Goalkeeper.HighBallJumps",
                "Goalkeeper.JumpThenDive",
                "Goalkeeper.DiveFilter",
                "Goalkeeper.BackwardRecovery",
                "Goalkeeper.PositionAssist",
                "Goalkeeper.PreShotCoverage",
                "Goalkeeper.PositionMode",
                "Goalkeeper.RespectManualMovement",
            }
            for _, k in ipairs(keys) do
                self._janitor:Add(self._store:OnChanged(k, function()
                    self:SyncFromStore()
                end))
            end
            self._janitor:Add(self._store:OnChanged("*", function()
                self:SyncFromStore()
            end))
        end

        function DmcGoalkeeperEngine:SyncFromStore()
            local gk = self._store:Get("Goalkeeper") or {}
            local prevEnabled = self._Config.Enabled
            self._Config.Enabled = gk.AutoDive == true
            self._Config.CloseRangeRush = gk.CloseRangeRush ~= false
            self._Config.HighBallJumps = gk.HighBallJumps ~= false
            self._Config.JumpThenDive = gk.JumpThenDive ~= false
            self._Config.DiveFilter = (gk.DiveFilter == "ALL" and "SMART") or (gk.DiveFilter or "SMART")
            self._Config.BackwardRecovery = gk.BackwardRecovery ~= false
            self._Config.PositionAssist = gk.PositionAssist ~= false
            self._Config.PreShotCoverage = gk.PreShotCoverage ~= false
            self._Config.PositionMode = gk.PositionMode or "THREATS"
            self._Config.RespectManualMovement = gk.RespectManualMovement ~= false

            if self._Config.Enabled and not prevEnabled then
                self._S.runtimeFailures = 0
                self._S.runtimeRetryAt = 0
                self._S.runtimeError = nil
                self._S.nextPlanAt = 0
            elseif not self._Config.Enabled and prevEnabled then
                self:ReleaseOwnedState(true)
                self:_status("OFF", "Manual controls untouched")
            end

            self._Rush.candidate = nil
            if self._M then
                self:_invalidateFrame(true)
            end
        end

        function DmcGoalkeeperEngine:_bindRemotes()
            if self._remotesReady then
                return
            end
            local stateRemote = GameModules.GetRemote("Ball", "State")
            local tackleRemote = GameModules.GetRemote("Ball", "Tackle")
            if not (stateRemote and tackleRemote) then
                return
            end
            self._remotesReady = true

            self._janitor:Connect(stateRemote.OnClientEvent, function(payload)
                if not self._S.alive or typeof(payload) ~= "table" or not self._M then
                    return
                end
                local lp = self._localPlayer or (Players and Players.LocalPlayer)
                self._localPlayer = lp
                local key = tostring(payload.BallId)

                if payload.Kind == "Movement" or payload.Kind == "Removed" then
                    self._S.catches[key] = nil
                    if payload.BallId == self._M.Renderer.GetMatchBallId() then
                        self._S.nextPlanAt = 0
                        local revision = payload.Kind == "Movement" and self:_trajectoryStamp(payload.State) or nil
                        local identified = revision and (revision.movementSequence ~= nil
                            or revision.actionId ~= nil or revision.flightStartedAt ~= nil)
                        if not (identified and self._S.keeperWait and self:_sameTrajectory(self._S.keeperWait.trajectory, revision)) then
                            self._S.keeperWait = nil
                            self._S.keeperContact = nil
                        end
                    end
                    return
                end

                if not lp or payload.Kind ~= "Owned" or payload.OwnerUserId ~= lp.UserId then
                    return
                end
                if not (payload.IsDiveCatch or payload.IsGoalkeeperJumpCatch) then
                    return
                end
                if self._S.catches[key] == payload.OwnerUserId then
                    return
                end

                self._S.catches[key] = payload.OwnerUserId
                self._Stats.CatchesObserved = self._Stats.CatchesObserved + 1

                local expectedId = self:_pendingActionId()
                local matched = expectedId ~= nil
                    and payload.ActionId == expectedId
                    and self._S.pending ~= nil
                    and payload.BallId == self._S.pending.ballId

                if matched then
                    self._Stats.ActionMatches = self._Stats.ActionMatches + 1
                end

                self:_status(
                    "CATCH OBSERVED",
                    matched and "Matching action ID" or "Catch confirmed"
                )

                if self._S.pending and payload.BallId == self._S.pending.ballId then
                    self._S.pending = nil
                end
            end, "DmcGK_StateRemote")

            self._janitor:Connect(tackleRemote.OnClientEvent, function(packet)
                if not self._S.alive or typeof(packet) ~= "table" or typeof(packet.Command) ~= "table" then
                    return
                end
                if packet.Protocol ~= "ActionCommand" or packet.Phase ~= "ExecuteRejected" then
                    return
                end

                local expectedId = self:_pendingActionId()
                if expectedId == nil or packet.Command.ActionId ~= expectedId then
                    return
                end

                self._Stats.Rejected = self._Stats.Rejected + 1
                local delay = math.max(0.25, tonumber(packet.CooldownRemainingSeconds) or 0.25)
                if finite(packet.CooldownEndsAt) then
                    delay = math.max(delay, packet.CooldownEndsAt - workspace:GetServerTimeNow())
                end

                self._S.nextActionAt = math.max(self._S.nextActionAt, os.clock() + delay)
                local ownedMotion = self._S.controller ~= nil
                self:_finishMotion(true)

                local lp = self._localPlayer or (Players and Players.LocalPlayer)
                if ownedMotion and lp and lp.Character and self._M and self._M.Presentation and type(self._M.Presentation.Stop) == "function" then
                    pcall(self._M.Presentation.Stop, lp.Character)
                end

                self._S.pending = nil
                self:_status("SERVER REJECTED", string.format("Wait %.2fs", delay))
            end, "DmcGK_TackleRemote")
        end

        function DmcGoalkeeperEngine:_report(key, message)
            if os.clock() >= (self._S.lastWarning[key] or 0) then
                self._S.lastWarning[key] = os.clock() + 4
                if self._Config.Debug then
                    warn("[LouisHub/DmcGK] " .. key .. ": " .. tostring(message))
                end
            end
        end

        function DmcGoalkeeperEngine:_flushStatusDisplay()
            if not self._S.displayCandidate then
                return
            end
            local clock = os.clock()
            if clock >= self._S.displayUntil and clock - self._S.displayCandidateSince >= self._Config.UIStatusDebounce then
                self._S.displayName = self._S.status
                self._S.displayDetail = self._S.detail
                self._S.displayCandidate = nil
            end
        end

        function DmcGoalkeeperEngine:_status(name, detail)
            self._S.status = name
            self._S.detail = detail or ""

            if self._S.displayName == name then
                self._S.displayDetail = self._S.detail
                self._S.displayCandidate = nil
                return
            end

            local event = name == "CATCH OBSERVED"
                or name == "SERVER REJECTED"
                or name == "JUMP QUEUED"
                or name == "CLOSE-RANGE RUSH"
                or string.sub(name, 1, 9) == "DIVE SENT"

            local immediate = event
                or name == "OFF"
                or name == "NO CHARACTER"
                or name == "WAITING FOR GK"
                or name == "RUNTIME ERROR"
                or name == "MANUAL SLIDE"
                or name == "MANUAL DODGE"
                or name == "RAGDOLL"
                or name == "ROUND TRANSITION"
                or name == "WINDOW UNFOCUSED"

            if immediate then
                self._S.displayName = name
                self._S.displayDetail = self._S.detail
                self._S.displayCandidate = nil
                self._S.displayUntil = os.clock() + (event and self._Config.UIEventHoldSeconds or 0)
                return
            end

            if self._S.displayCandidate ~= name then
                self._S.displayCandidate = name
                self._S.displayCandidateSince = os.clock()
            end
            self:_flushStatusDisplay()
        end

        function DmcGoalkeeperEngine:_now()
            return self._M.Clock.GetSmoothedServerTime()
        end

        function DmcGoalkeeperEngine:_inputActive()
            if not self._S.focused or UserInputService:GetFocusedTextBox() then
                return true
            end
            for _, key in ipairs({
                Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
                Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
            }) do
                if UserInputService:IsKeyDown(key) then
                    return true
                end
            end
            return self._S.stick.Magnitude > 0.12 or next(self._S.touches) ~= nil
        end

        function DmcGoalkeeperEngine:_recordRequest(kind, frame)
            self._Stats.Requests = self._Stats.Requests + 1
            if kind == "JUMP" then
                self._Stats.JumpRequests = self._Stats.JumpRequests + 1
            elseif kind == "DIVE" then
                self._Stats.DiveRequests = self._Stats.DiveRequests + 1
            end
            local key = frame and frame.flightKey
            if key and not self._S.countedFlights[key] then
                self._S.countedFlights[key] = true
                self._Stats.FlightsActedOn = self._Stats.FlightsActedOn + 1
            end
        end

        function DmcGoalkeeperEngine:_resetPositionTarget()
            self._S.positionActive = false
            self._S.positionTarget = nil
            self._S.positionKey = nil
        end

        function DmcGoalkeeperEngine:_noteMoveRelease(reason)
            self._S.lastReleaseReason = reason
            self._S.releaseReasons[reason] = (self._S.releaseReasons[reason] or 0) + 1
            return reason
        end

        function DmcGoalkeeperEngine:_releaseMove(allowWrite)
            local S = self._S
            local M = self._M
            local character, owned = S.moveCharacter, S.ownedMove
            self:_resetPositionTarget()

            local function released(reason)
                if S.moveCharacter == character and S.ownedMove == owned then
                    S.ownedMove = nil
                    S.moveCharacter = nil
                end
                return reason == "NONE" and reason or self:_noteMoveRelease(reason)
            end

            if not owned or owned.Magnitude == 0 then return released("NONE") end
            if not character or not character.Parent or not M then return released("CHARACTER_GONE") end
            if not allowWrite then return released("YIELD_WITHOUT_WRITE") end
            if self:_inputActive() and S.focused and not UserInputService:GetFocusedTextBox() then
                return released("MANUAL_INPUT")
            end

            local current = M.Controllers.GetMoveCommand(character)
            if current.Magnitude == 0 then return released("ALREADY_ZERO") end
            if current.Unit:Dot(owned.Unit) <= 0.999 then return released("COMMAND_CHANGED") end

            assert(M.Controllers.SetMoveCommand(character, Vector3.zero) ~= false, "Automatic movement stop was refused")
            S.releaseWrites = S.releaseWrites + 1
            return released("STOPPED")
        end

        function DmcGoalkeeperEngine:_invalidateFrame(allowWrite)
            self._S.lastFrame = nil
            self._S.keeperWait = nil
            self._S.keeperContact = nil
            self._S.allowPositioning = false
            self._S.coverageFrame = nil
            self._S.coverageNextAt = 0
            self._S.nextPlanAt = 0
            self:_releaseMove(allowWrite)
        end

        function DmcGoalkeeperEngine:_releaseMotionLock(lease)
            if not lease or not lease.lockHeld then
                return true
            end
            local ok, err = pcall(self._M.Movement.UnlockMovement, lease.lockName)
            ok = ok and err ~= false
            if ok then
                lease.lockHeld = false
                self._S.ownLockReleases = self._S.ownLockReleases + 1
                self._S.retiredLocks[lease.lockName] = nil
            else
                self._S.retiredLocks[lease.lockName] = lease
                self:_report("OWN LOCK RELEASE", err)
            end
            return ok
        end

        function DmcGoalkeeperEngine:_releaseMotionController(lease)
            if not lease or not lease.cancelPending then
                return true
            end
            local ok, result = pcall(lease.controller.Cancel)
            if ok and result ~= false then
                lease.cancelPending = false
                self._S.retiredMotions[lease] = nil
                return true
            end
            self._S.retiredMotions[lease] = true
            self:_report("OWN MOTION CANCEL", result)
            return false
        end

        function DmcGoalkeeperEngine:_finishMotion(cancel, expected)
            local lease = self._S.motionLease
            if not lease or (expected and lease ~= expected) then
                return false
            end
            self._S.motionLease = nil
            local active = lease.controller
            if self._S.controller == active then
                self._S.controller = nil
            end
            lease.closed = true
            local canceled = true
            if active and cancel then
                lease.cancelPending = true
                canceled = self:_releaseMotionController(lease)
            end
            local unlocked = self:_releaseMotionLock(lease)
            return canceled and unlocked
        end

        function DmcGoalkeeperEngine:_serviceOwnedMotion()
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            for lease in pairs(self._S.retiredMotions) do
                if os.clock() >= (lease.cancelRetryAt or 0) then
                    lease.cancelRetryAt = os.clock() + 1
                    self:_releaseMotionController(lease)
                end
            end
            for _, lease in pairs(self._S.retiredLocks) do
                if os.clock() >= (lease.retryAt or 0) then
                    lease.retryAt = os.clock() + 1
                    self:_releaseMotionLock(lease)
                end
            end
            local lease = self._S.motionLease
            if not lease then return end
            if not lease.root.Parent or (lp and lp.Character ~= lease.character) then
                self:_finishMotion(true, lease)
                return
            end
            if lease.controller and type(lease.controller.IsActive) == "function" then
                local ok, active = pcall(lease.controller.IsActive)
                if ok and active == false then
                    self:_finishMotion(false, lease)
                    return
                end
            end
            if os.clock() >= lease.deadline then
                self:_report("OWN MOTION TIMEOUT", "Releasing unfinished dive")
                self:_finishMotion(true, lease)
            end
        end

        function DmcGoalkeeperEngine:_manualJumpHeld()
            local M = self._M
            if not (M and M.Keybinds and type(M.Keybinds.Get) == "function") then
                return false
            end
            local ok, held = pcall(function()
                local binding = M.Keybinds.Get("Jump")
                for _, key in ipairs(binding.KeyCodes or {}) do
                    for _, linked in ipairs(M.Keybinds.GetLinkedKeyCodes(key)) do
                        if M.Keybinds.IsGamepadKeyCode(linked) then
                            if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, linked) then
                                return true
                            end
                        elseif UserInputService:IsKeyDown(linked) then
                            return true
                        end
                    end
                end
                for _, inputType in ipairs(binding.InputTypes or {}) do
                    if inputType == Enum.UserInputType.MouseButton1
                        or inputType == Enum.UserInputType.MouseButton2
                        or inputType == Enum.UserInputType.MouseButton3 then
                        if UserInputService:IsMouseButtonPressed(inputType) then
                            return true
                        end
                    end
                end
                return false
            end)
            if not ok then
                return true
            end
            return held == true
        end

        function DmcGoalkeeperEngine:_releaseJumpLatch()
            local jump = self._S.jump
            if jump and jump.latch then
                if not self:_manualJumpHeld() and self._M and self._M.Movement then
                    assert(self._M.Movement.ReleaseJump() ~= false, "Jump latch release was refused")
                end
                jump.latch = false
            end
            return true
        end

        function DmcGoalkeeperEngine:_cancelOwnedJumpQueue()
            local queued = self._S.jump and self._S.jump.phase == "QUEUED"
            if not queued then
                return false
            end
            if not self:_manualJumpHeld() and self._M and self._M.Movement then
                self._S.jumpBlockOwned = true
                local ok, err = pcall(self._M.Movement.SetJumpStateBlocked, self._S.moveLock .. ".Queue", true)
                local released, releaseError = pcall(self._M.Movement.SetJumpStateBlocked, self._S.moveLock .. ".Queue", false)
                ok = ok and err ~= false
                released = released and releaseError ~= false
                self._S.jumpBlockOwned = not released
                assert(ok and released, "Queued jump cancellation was not confirmed")
            end
            self:_releaseJumpLatch()
            self._S.jump = nil
            if self._S.pending and self._S.pending.kind == "JUMP" then
                self._S.pending = nil
            end
            return true
        end

        function DmcGoalkeeperEngine:_authorizedFrame(frame)
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            return self._S.alive
                and self._Config.Enabled
                and self._S.focused
                and not self:_isUiBusy()
                and frame
                and lp and lp.Character == frame.character
                and frame.humanoid.Health > 0
                and self._M.Match.IsGoalkeeperCharacter(frame.character)
                and os.clock() >= self._S.manualActionUntil
        end

        function DmcGoalkeeperEngine:_blocked(character, root)
            local M = self._M
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            if next(self._S.retiredMotions) or next(self._S.retiredLocks) then
                return "OWN CLEANUP PENDING"
            end
            if M.Controllers.IsSuspended(character) then
                return "CONTROLLER SUSPENDED"
            end
            local isRagdolled
            if type(M.Ragdoll.IsLocallyRagdolled) == "function" then
                isRagdolled = M.Ragdoll.IsLocallyRagdolled(lp)
            elseif type(M.Ragdoll.IsEnabled) == "function" then
                isRagdolled = M.Ragdoll.IsEnabled(character)
            else
                return "RAGDOLL CHECK UNAVAILABLE"
            end
            if isRagdolled then
                return "RAGDOLL"
            end
            if (M.Freeze and M.Freeze.IsFrozen and M.Freeze.IsFrozen())
                or (M.Replay and M.Replay.IsActive and M.Replay.IsActive()) then
                return "ROUND TRANSITION"
            end
            if M.Slide and M.Slide.IsSlideTackling and M.Slide.IsSlideTackling() then
                return "MANUAL SLIDE"
            end
            if M.Dodge and M.Dodge.IsDribbling and M.Dodge.IsDribbling() then
                return "MANUAL DODGE"
            end
            if M.Dive.IsDiveConstraintActive(root) then
                return "DIVE IN PROGRESS"
            end
            if lp and M.Locks.HasGoalkeeperDiveBlock(lp, M.Renderer.GetVolleyLockUserId()) then
                return "ACTION LOCK"
            end
            if #M.Movement.GetZeroWalkSpeedSources() > 0 then
                return "MOVEMENT LOCK"
            end
            return nil
        end

        function DmcGoalkeeperEngine:_contextFor(root, state)
            local M = self._M
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local goal = M.Practice and M.Practice.GetDefendedGoalPart and M.Practice.GetDefendedGoalPart()
            local mode, team, attack = "PRACTICE", nil, nil

            if not goal then
                team = lp and M.Teams.GetActorTeamName(lp)
                if not team then return nil end
                local map = workspace:FindFirstChild("Map")
                local data = map and map:FindFirstChild("Data")
                local home = data and data:FindFirstChild(team)
                local opponent = data and data:FindFirstChild(M.Match.GetOpposingTeamName(team))
                goal = home and home:FindFirstChild("Goal")
                attack = opponent and opponent:FindFirstChild("Goal")
                mode = "MATCH"
            end

            if not (goal and goal:IsA("BasePart")) then
                return nil
            end

            local forward
            if attack and attack:IsA("BasePart") then
                forward = unitVec(attack.Position - goal.Position)
            else
                local cached = self._S.goalBasis[goal]
                if cached and cached.frame == goal.CFrame then
                    forward = cached.forward
                else
                    local axis = goal.Size.X < goal.Size.Z * 0.5 and goal.CFrame.RightVector or goal.CFrame.LookVector
                    forward = unitVec(axis)
                    local reference = root.Position - goal.Position
                    if math.abs(flatVec(reference):Dot(forward)) < 0.3 and state and state.Position then
                        reference = state.Position - goal.Position
                    end
                    if reference:Dot(forward) < 0 then
                        forward = -forward
                    end
                    if cached and cached.forward:Dot(forward) < 0 then
                        forward = -forward
                    end
                    self._S.goalBasis[goal] = { frame = goal.CFrame, forward = forward }
                end
            end

            return {
                goal = goal,
                team = team,
                mode = mode,
                forward = forward,
                right = Vector3.new(-forward.Z, 0, forward.X),
            }
        end

        function DmcGoalkeeperEngine:_goalHalfWidth(context)
            local goal = context.goal
            local frame, size, axis = goal.CFrame, goal.Size, context.right
            return math.max(0.5, (
                math.abs(frame.RightVector:Dot(axis)) * size.X
                + math.abs(frame.UpVector:Dot(axis)) * size.Y
                + math.abs(frame.LookVector:Dot(axis)) * size.Z
            ) * 0.5)
        end

        function DmcGoalkeeperEngine:_readBall()
            local M = self._M
            local ballId = M.Renderer.GetMatchBallId()
            local owner = M.Renderer.GetOwnedUserId()
            if owner ~= nil then
                return { phase = "OWNED", ballId = ballId, owner = owner }
            end
            local state, world = M.Renderer.GetAuthoritativeMovementState()
            if not state or not world then
                local source = M.Renderer.GetTerminalVisualSourceKind and M.Renderer.GetTerminalVisualSourceKind() or nil
                return { phase = "UNAVAILABLE", ballId = ballId, source = source }
            end
            if not finiteVector(state.Position) or not finiteVector(state.Velocity) then
                return { phase = "INVALID", ballId = ballId }
            end
            return {
                phase = state.VolleyUserId and "VOLLEY" or "MOVEMENT",
                state = state,
                world = world,
                ballId = ballId,
                flightKey = tostring(ballId) .. ":" .. (
                    finite(state.FlightStartedAt) and ("flight:" .. tostring(state.FlightStartedAt))
                    or (finite(state.ActionId) and ("action:" .. tostring(state.ActionId))
                    or ("legacy:" .. tostring(state.StartedAt)))
                ),
            }
        end

        function DmcGoalkeeperEngine:_unavailableStatus(ball, context)
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local mode = context and context.mode or "CLIENT"
            if ball.phase == "OWNED" then
                self._S.missingSince = nil
                self._S.ballInfo = (lp and ball.owner == lp.UserId) and "Held by you" or "Held by another actor"
                self:_status("READY / " .. mode, "Ball: " .. self._S.ballInfo .. "; positioning paused")
            elseif ball.phase == "VOLLEY" then
                self._S.missingSince = nil
                self._S.ballInfo = "Volley locked"
                self:_status("VOLLEY LOCK / " .. mode, "No automatic action")
            else
                self._S.missingSince = self._S.missingSince or os.clock()
                self._S.ballInfo = ball.phase == "INVALID" and "Invalid trajectory" or "No movement trajectory"
                if os.clock() - self._S.missingSince >= self._Config.MissingStateDisplayDelay then
                    self:_status("NO BALL STATE / " .. mode, self._S.ballInfo .. "; actions paused")
                else
                    self:_status("READY / " .. mode, "Ball state transition; actions paused")
                end
            end
        end

        function DmcGoalkeeperEngine:_trajectoryStamp(state)
            if not state or not finiteVector(state.Position) or not finiteVector(state.Velocity) then
                return nil
            end
            return {
                movementSequence = finite(state.MovementSequence) and state.MovementSequence or nil,
                actionId = finite(state.ActionId) and state.ActionId or nil,
                flightStartedAt = finite(state.FlightStartedAt) and state.FlightStartedAt or nil,
                radius = finite(state.Radius) and state.Radius or nil,
                blockedGoalTeam = state.BlockedGoalTeamName,
            }
        end

        function DmcGoalkeeperEngine:_sameTrajectory(a, b)
            if a == b then return true end
            if not a or not b then return false end
            return a.movementSequence == b.movementSequence
                and a.actionId == b.actionId
                and a.flightStartedAt == b.flightStartedAt
                and a.radius == b.radius
                and a.blockedGoalTeam == b.blockedGoalTeam
        end

        function DmcGoalkeeperEngine:_trajectoryChanged(frame, ball)
            local before, state = frame.sourceTrajectory, ball.state
            if not before or not state then return false end
            if not finiteVector(state.Position) or not finiteVector(state.Velocity) then return true end
            local sequence = finite(state.MovementSequence) and state.MovementSequence or nil
            local actionId = finite(state.ActionId) and state.ActionId or nil
            local flightStartedAt = finite(state.FlightStartedAt) and state.FlightStartedAt or nil
            local radius = finite(state.Radius) and state.Radius or nil
            return before.movementSequence ~= sequence or before.actionId ~= actionId
                or before.flightStartedAt ~= flightStartedAt
                or before.radius ~= radius or before.blockedGoalTeam ~= state.BlockedGoalTeamName
        end

        local function plannerSetting(value, fallback, low, high)
            return math.clamp(finite(value) and value or fallback, low, high)
        end

        function DmcGoalkeeperEngine:_plannerDeadline(frame)
            local anchor = frame.plannerAnchor or frame.readClock
            local normalHz = plannerSetting(self._Config.PlannerHz, 12, 1, 120)
            local urgentHz = math.max(normalHz, plannerSetting(self._Config.CloseShotPlannerHz, 30, 1, 120))
            local urgentWindow = plannerSetting(self._Config.UrgentShotSeconds, 0.55, 0.01, 2)
            local hz = finite(frame.eta) and frame.eta <= urgentWindow and urgentHz or normalHz
            local deadline = anchor + 1 / hz
            if finite(frame.launchAt) then
                deadline = math.min(deadline, frame.launchAt)
            end
            return deadline
        end

        function DmcGoalkeeperEngine:_trackPlanWindow(frame, plan)
            frame.launchAt = plan and plan.kind == "DIVE" and finite(plan.delay)
                and plan.delay > 0 and (frame.readClock + plan.delay) or nil
        end

        function DmcGoalkeeperEngine:_snapshot(character, root, humanoid)
            local M = self._M
            local readClock = os.clock()
            local ball = self:_readBall()
            if ball.phase ~= "MOVEMENT" then
                return nil, ball.phase, ball
            end

            local state, world = ball.state, ball.world
            local sourceTrajectory = self:_trajectoryStamp(state)
            local context = self:_contextFor(root, state)
            if not context then
                return nil, "WAITING FOR TEAM / GOAL"
            end

            local timestamp = self:_now()
            if not finite(timestamp) then
                return nil, "CLOCK UNAVAILABLE"
            end
            if finite(state.UpdatedAt) and state.UpdatedAt > timestamp + 0.10 then
                return nil, "WAITING FOR STATE TIME"
            end
            if finite(state.UpdatedAt) then
                timestamp = math.max(timestamp, state.UpdatedAt)
            end

            local current = M.Physics.GetStateAtTime(state, timestamp, world, {})
            if typeof(current) ~= "table" or not finiteVector(current.Position) or not finiteVector(current.Velocity) then
                return nil, "INVALID PREDICTED STATE"
            end

            local radius = current.Radius or M.Physics.BallRadius
            if not finite(radius) or radius <= 0 then
                return nil, "INVALID BALL RADIUS"
            end

            local position, crossingTime
            if not (context.team and state.BlockedGoalTeamName == context.team
                and type(M.Match.AreOwnGoalsEnabled) == "function" and not M.Match.AreOwnGoalsEnabled()) then
                position, crossingTime = M.Prediction.GetGoalCrossing(
                    current,
                    world,
                    context.goal,
                    timestamp,
                    M.Prediction.Constants.GoalCrossingMaximumPredictionSeconds
                )
            end

            if position ~= nil and (not finiteVector(position) or not finite(crossingTime)) then
                return nil, "INVALID GOAL CROSSING"
            end

            local landed = M.Controllers.IsLanded(character, humanoid)
            local humanoidState = M.Controllers.GetHumanoidState(character, humanoid)
            local receiveAirborne = humanoidState == Enum.HumanoidStateType.Jumping
                or humanoidState == Enum.HumanoidStateType.Freefall
            local floorY = M.Grounding.GetStandingY(humanoid, root)
            if not finite(floorY) then
                floorY = root.Position.Y
            end

            local jumpSpeed = humanoid.UseJumpPower
                and humanoid.JumpPower
                or math.sqrt(math.max(0, 2 * workspace.Gravity * humanoid.JumpHeight))

            local movementVelocity = flatVec(M.Controllers.GetLocomotionVelocity(character, humanoid))

            return {
                character = character,
                root = root,
                humanoid = humanoid,
                rootCF = root.CFrame,
                velocity = root.AssemblyLinearVelocity,
                movementVelocity = movementVelocity,
                floorY = floorY,
                landed = landed,
                receiveAirborne = receiveAirborne,
                jumpSpeed = jumpSpeed,
                gravity = workspace.Gravity,
                state = current,
                world = world,
                at = timestamp,
                readClock = readClock,
                sourceTrajectory = sourceTrajectory,
                lastKickerUserId = state.LastKickerUserId,
                launchAt = nil,
                context = context,
                ballId = ball.ballId,
                flightKey = ball.flightKey,
                goalPosition = position,
                goalTime = crossingTime,
                eta = position and finite(crossingTime) and (crossingTime - timestamp) or nil,
                radius = radius,
            }
        end

        function DmcGoalkeeperEngine:_naturalRoot(f, t)
            local dy = 0
            if not f.landed then
                dy = math.max(f.floorY - f.rootCF.Position.Y, f.velocity.Y * t - 0.5 * f.gravity * t * t)
            end
            return f.rootCF + f.movementVelocity * t + Vector3.new(0, dy, 0)
        end

        function DmcGoalkeeperEngine:_holdLandingTime(f)
            if not f.receiveAirborne then return 0 end
            local height = math.max(0, f.rootCF.Position.Y - f.floorY)
            local velocity = f.velocity.Y
            if f.gravity > 0 then
                local speed = math.sqrt(velocity * velocity + 2 * f.gravity * height)
                if velocity < 0 then
                    return 2 * height / (speed - velocity)
                end
                return (velocity + speed) / f.gravity
            end
            return velocity < 0 and height / -velocity or math.huge
        end

        function DmcGoalkeeperEngine:_jumpedRoot(f, t, queueDelay)
            local elapsed = math.max(0, t - queueDelay)
            local rise = math.max(0, f.jumpSpeed * elapsed - 0.5 * f.gravity * elapsed * elapsed)
            return f.rootCF + f.movementVelocity * t + Vector3.new(0, rise, 0)
        end

        function DmcGoalkeeperEngine:_diveRoot(f, plan, t)
            local M = self._M
            local elapsed = math.max(0, t - plan.delay)
            local assist = plan.assist
            local distance = M.Dive.Constants.Distance + (assist and assist.ExtraDistance or 0)
            local scale = assist and assist.TravelScale or 1
            local vertical = assist and assist.InitialVerticalVelocity or M.Dive.Constants.InitialVerticalVelocity
            local gravity = assist and assist.Gravity or M.Dive.Constants.GravityStudsPerSecondSquared
            local direction = plan.direction
            if assist and assist.YawRadians ~= 0 then
                direction = M.Dive.RotateFlatDirection(direction, assist.YawRadians)
            end
            local travel = M.Dive.GetTravel(elapsed * scale, distance)
            local rise = math.max(f.floorY - plan.origin.Position.Y, vertical * elapsed + 0.5 * gravity * elapsed * elapsed)
            return plan.origin + direction * travel + Vector3.new(0, rise, 0)
        end

        function DmcGoalkeeperEngine:_rootAt(f, plan, t)
            if plan.kind == "HOLD" then
                return self:_naturalRoot(f, t)
            elseif plan.kind == "JUMP" then
                return self:_jumpedRoot(f, t, plan.queueDelay)
            end
            return self:_diveRoot(f, plan, t)
        end

        function DmcGoalkeeperEngine:_sampleFlight(f, horizon)
            local M = self._M
            local points = { { t = 0, p = f.state.Position } }
            if not finite(horizon) or horizon <= 0 then
                return points
            end
            local step = math.clamp(self._Config.SampleStep, 0.0025, 0.025)
            if f.eta and f.eta <= self._Config.UrgentShotSeconds then
                step = math.min(step, 0.005)
            end
            local a, b, state = {}, {}, f.state
            local settled = false
            local t = 0
            while t < horizon - 0.000001 do
                t = math.min(horizon, t + step)
                if not settled then
                    local output = state == a and b or a
                    state = M.Physics.GetStateAtTime(state, f.at + t, f.world, output)
                    settled = state.Mode == "Resting"
                        and type(M.Physics.IsStateSettled) == "function"
                        and M.Physics.IsStateSettled(state, f.world)
                end
                points[#points + 1] = { t = t, p = state.Position }
            end
            return points
        end

        local function paddedBox(source, amount)
            return {
                Size = source.Size + Vector3.new(amount, amount, amount),
                CFrameOffset = source.CFrameOffset,
                Shape = source.Shape,
            }
        end

        function DmcGoalkeeperEngine:_receiveBox(f, plan, airborne)
            local M = self._M
            if plan.kind == "HOLD" then
                return M.Hitboxes.ExtendToFeet(airborne and M.Hitboxes.AirReceive or M.Hitboxes.Receive, f.humanoid, f.root)
            elseif plan.kind == "JUMP" then
                return paddedBox(M.Hitboxes.AirReceive, f.radius * 2)
            end
            local padding = math.max(M.Contacts.Constants.ContactPadding or 1.25, f.radius * 2)
            return paddedBox(M.Hitboxes.AirReceive, padding)
        end

        function DmcGoalkeeperEngine:_diveContactBounds(f, plan)
            local M = self._M
            local box = M.Hitboxes.AirReceive
            local padding = M.Contacts.Constants.ContactPadding or 1.25
            if not box or not finiteVector(box.Size) or box.Size.X <= 0 or box.Size.Y <= 0 or box.Size.Z <= 0
                or not finite(padding) or padding < 0 or not finite(f.radius) or f.radius <= 0
                or typeof(box.CFrameOffset) ~= "CFrame" or not finiteVector(box.CFrameOffset.Position)
                or typeof(plan.origin) ~= "CFrame" or not finiteVector(plan.origin.Position) then
                return nil, nil
            end
            padding = math.max(1.25, padding, f.radius * 2)
            local half = (box.Size + Vector3.new(padding, padding, padding)) * 0.5
            local basis = plan.origin * box.CFrameOffset
            local right, up, look = basis.RightVector, basis.UpVector, basis.LookVector
            local offset = plan.origin:VectorToWorldSpace(box.CFrameOffset.Position)
            if not finiteVector(right) or not finiteVector(up) or not finiteVector(look) or not finiteVector(offset) then
                return nil, nil
            end
            local p = plan.origin.Position
            local margin = 0.01 + math.max(math.abs(p.X), math.abs(p.Y), math.abs(p.Z)) * 0.000001
            local extent = Vector3.new(
                math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(look.X) * half.Z + margin,
                math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(look.Y) * half.Z + margin,
                math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(look.Z) * half.Z + margin
            )
            if not finiteVector(extent) then return nil, nil end
            return offset, extent
        end

        function DmcGoalkeeperEngine:_inspectPath(f, plan, points, requireContact)
            local M = self._M
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local first = (plan.kind == "DIVE" or plan.kind == "JUMP_DIVE") and plan.delay
                or (plan.kind == "JUMP" and (plan.queueDelay + self._Config.SampleStep) or 0)

            local last = math.min(
                f.eta - self._Config.GoalMarginSeconds,
                (plan.kind == "DIVE" or plan.kind == "JUMP_DIVE")
                    and (plan.delay + M.Dive.Constants.HitboxCurveSeconds)
                    or self._Config.PredictionHorizon
            )

            if plan.kind == "JUMP" and f.gravity > 0 then
                last = math.min(last, plan.queueDelay + 2 * f.jumpSpeed / f.gravity)
            end
            if last <= first then return nil end

            local groundBox = self:_receiveBox(f, plan)
            local landingAt = plan.kind == "HOLD" and self:_holdLandingTime(f) or 0
            local airBox = landingAt > 0 and self:_receiveBox(f, plan, true) or nil
            local contact, nearest, deepest = nil, math.huge, 0
            local previousRoot, previousTime
            local isDive = plan.kind == "DIVE" or plan.kind == "JUMP_DIVE"
            local boundOffset, boundExtent, contactOptions
            if isDive then
                boundOffset, boundExtent = self:_diveContactBounds(f, plan)
                contactOptions = { BallRadius = f.radius }
            end

            for i = 2, #points do
                local left, right = points[i - 1], points[i]
                if right.t > first and left.t < last then
                    local t0 = math.max(first, left.t)
                    local stop = math.min(last, right.t)
                    while t0 < stop do
                        local airborne = airBox ~= nil and t0 < landingAt
                        local t1 = airborne and math.min(stop, landingAt) or stop
                        local box = airborne and airBox or groundBox
                        local width = right.t - left.t
                        local p0 = left.p:Lerp(right.p, (t0 - left.t) / width)
                        local p1 = left.p:Lerp(right.p, (t1 - left.t) / width)
                        local r0 = previousTime == t0 and previousRoot or self:_rootAt(f, plan, t0)
                        local r1 = self:_rootAt(f, plan, t1)
                        previousRoot, previousTime = r1, t1

                        local relativeHeight = p1.Y - r1.Position.Y
                        local relativeEnd
                        local measureMiss = true
                        if boundExtent and boundOffset then
                            relativeEnd = p1 - r1.Position - boundOffset
                            local dx = math.max(math.abs(relativeEnd.X) - boundExtent.X, 0)
                            local dy = math.max(math.abs(relativeEnd.Y) - boundExtent.Y, 0)
                            local dz = math.max(math.abs(relativeEnd.Z) - boundExtent.Z, 0)
                            local threshold = math.max(nearest, 0.0001)
                            measureMiss = not (dx * dx + dy * dy + dz * dz > threshold * threshold)
                        end

                        if measureMiss and (not isDive or relativeHeight <= M.Dive.Constants.MaximumSaveHeight) then
                            local miss, localPoint = M.Hitboxes.GetMissVector(r1 * box.CFrameOffset, box, p1)
                            nearest = math.min(nearest, miss.Magnitude)
                            if miss.Magnitude < 0.0001 then
                                local h = box.Size * 0.5
                                local radial = math.sqrt((localPoint.X / h.X) ^ 2 + (localPoint.Z / h.Z) ^ 2)
                                deepest = math.max(deepest, 1 - math.max(radial, math.abs(localPoint.Y / h.Y)))
                            end
                        end

                        local alpha
                        if isDive then
                            local possible = not contact or t0 < contact
                            if possible and boundExtent and boundOffset and relativeEnd then
                                local a = p0 - r0.Position - boundOffset
                                local b, h = relativeEnd, boundExtent
                                possible = not (
                                    (a.X > h.X and b.X > h.X) or (a.X < -h.X and b.X < -h.X)
                                    or (a.Y > h.Y and b.Y > h.Y) or (a.Y < -h.Y and b.Y < -h.Y)
                                    or (a.Z > h.Z and b.Z > h.Z) or (a.Z < -h.Z and b.Z < -h.Z)
                                )
                            end
                            if possible and contactOptions and lp then
                                contactOptions.StartRootCFrame = r0
                                contactOptions.EndRootCFrame = r1
                                local hit = M.Contacts.FindDiveSaveContact(lp, p0, p1, contactOptions)
                                alpha = hit and hit.Alpha
                            end
                        else
                            alpha = M.Hitboxes.GetSegmentEnterAlpha({ CFrame = r1 }, box, p0 + r1.Position - r0.Position, p1)
                        end

                        if finite(alpha) and alpha >= 0 and alpha <= 1 then
                            local time = t0 + (t1 - t0) * alpha
                            if (not airborne or time < landingAt) and time < f.eta - self._Config.GoalMarginSeconds - 0.000001 then
                                contact = contact and math.min(contact, time) or time
                                nearest = 0
                            end
                        end
                        t0 = t1
                    end
                end
                if right.t >= last then break end
            end

            if requireContact and not contact then return nil end
            if nearest == math.huge then return nil end
            return { time = contact, miss = nearest, clearance = math.max(0, deepest) }
        end

        function DmcGoalkeeperEngine:_allowedDirections(f)
            local filter = self._Config.DiveFilter
            local result
            if filter == "FORWARD" then
                result = { "F" }
            elseif filter == "LEFT" then
                result = { "L", "LF" }
            elseif filter == "RIGHT" then
                result = { "R", "RF" }
            elseif filter == "SIDES" then
                result = { "L", "R", "LF", "RF" }
            else
                result = { "F", "L", "R", "LF", "RF" }
            end

            if self._Config.BackwardRecovery and (filter == "SMART" or filter == "ALL") then
                local passed = (f.state.Position - f.rootCF.Position):Dot(f.context.forward) < -1
                local high = f.state.Position.Y - f.rootCF.Position.Y > self._M.Hitboxes.AirReceive.Size.Y * 0.5
                if passed or high or (f.eta and f.eta <= self._Config.UrgentShotSeconds) then
                    table.insert(result, "B")
                    table.insert(result, "LB")
                    table.insert(result, "RB")
                end
            end
            return result
        end

        function DmcGoalkeeperEngine:_makeDive(f, kind, delay, name)
            local M = self._M
            local basis = CFrame.lookAt(f.rootCF.Position, f.rootCF.Position + f.context.forward)
            local choice = M.Dive.GetDirectionChoiceByName(name)
            local origin = kind == "JUMP_DIVE"
                and self:_jumpedRoot(f, delay, self._S.queueEstimate)
                or self:_naturalRoot(f, delay)

            return {
                kind = kind,
                delay = delay,
                name = name,
                choice = choice,
                direction = M.Dive.GetWorldDirection(choice, basis, f.context.forward),
                origin = origin,
                basis = basis,
                queueDelay = self._S.queueEstimate,
            }
        end

        local function actionCost(plan, hit)
            if plan.kind == "HOLD" then
                return -10
            end
            local cost = plan.kind == "JUMP_DIVE" and 2 or (plan.kind == "JUMP" and 0.9 or 1)
            if plan.name == "B" or plan.name == "LB" or plan.name == "RB" then
                cost = cost + 0.18
            end
            return cost + plan.delay * 0.8 - hit.clearance * 0.7 + hit.time * 0.05
        end

        function DmcGoalkeeperEngine:_prepareAssist(f, plan)
            local M = self._M
            local proxy = { CFrame = plan.origin, Position = plan.origin.Position }
            local assist = M.Assist.GetAssist(f.state, f.world, proxy, plan.direction, f.at + plan.delay)
            if not assist then return nil end
            assist = table.clone(assist)
            if plan.kind == "DIVE" and plan.delay == 0 then
                M.Assist.DropBlockedLaunchYaw(f.root, plan.direction, assist)
            end
            return assist
        end

        function DmcGoalkeeperEngine:_evaluateDive(f, kind, delay, name, points, prepared)
            local base = prepared or self:_makeDive(f, kind, delay, name)
            base.useAssist = false

            local hit
            if prepared then
                hit = base.rawContact
                base.rawContact = nil
                if hit and not hit.time then hit = nil end
            else
                hit = self:_inspectPath(f, base, points, true)
            end

            local best
            if hit then
                base.contact = hit
                base.score = actionCost(base, hit)
                best = base
            end

            local assist = self:_prepareAssist(f, base)
            if assist then
                local corrected = table.clone(base)
                corrected.assist = assist
                corrected.useAssist = true
                local correctedHit = self:_inspectPath(f, corrected, points, true)
                if correctedHit then
                    corrected.contact = correctedHit
                    corrected.score = actionCost(corrected, correctedHit)
                    if not best or corrected.score < best.score - 0.001 then
                        best = corrected
                    end
                end
            end
            return best
        end

        local function choosePlan(candidates)
            table.sort(candidates, function(a, b)
                if a.score ~= b.score then return a.score < b.score end
                if a.contact.time ~= b.contact.time then return a.contact.time < b.contact.time end
                return tostring(a.name or a.kind) < tostring(b.name or b.kind)
            end)
            return candidates[1]
        end

        function DmcGoalkeeperEngine:_divePathMayReach(f, points, horizon)
            local M = self._M
            local assist = M.Assist and M.Assist.Constants
            local dive = M.Dive.Constants
            local box = M.Hitboxes.AirReceive
            local extra = assist and assist.MaximumExtraReachStuds
            local distance = dive and dive.Distance
            local padding = M.Contacts.Constants.ContactPadding or 1.25

            if not finite(extra) or extra < 0 or not finite(distance) or distance < 0
                or not finite(padding) or padding < 0 or not finite(f.radius) or f.radius <= 0
                or not finite(horizon) or horizon <= 0 or not finiteVector(f.rootCF.Position)
                or not finiteVector(f.movementVelocity) or not box or not finiteVector(box.Size)
                or box.Size.X <= 0 or box.Size.Y <= 0 or box.Size.Z <= 0
                or typeof(box.CFrameOffset) ~= "CFrame" or not finiteVector(box.CFrameOffset.Position) or #points < 2 then
                return true
            end

            padding = math.max(1.25, padding, f.radius * 2)
            local contactSize = box.Size + Vector3.new(padding, padding, padding)
            local reach = distance + extra + contactSize.Magnitude * 0.5 + box.CFrameOffset.Position.Magnitude + 0.05
            local start = f.rootCF.Position
            local finish = start + f.movementVelocity * horizon
            if not finite(reach) or not finiteVector(finish) then return true end

            local minX, maxX = math.huge, -math.huge
            local minZ, maxZ = math.huge, -math.huge
            for _, point in ipairs(points) do
                local p = point.p
                if not finiteVector(p) then return true end
                minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
                minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
            end

            return not (maxX < math.min(start.X, finish.X) - reach
                or minX > math.max(start.X, finish.X) + reach
                or maxZ < math.min(start.Z, finish.Z) - reach
                or minZ > math.max(start.Z, finish.Z) + reach)
        end

        --====================================================================
        -- KEEPER TIMING (Receiver/Blocker Postpone Protection)
        --====================================================================
        local KEEPER_FORECAST_SECONDS = 0.35
        local KEEPER_LAUNCH_RESERVE = 0.10
        local KEEPER_ORDER_MARGIN = 0.035
        local KEEPER_MIN_WAIT = 0.015
        local KEEPER_URGENT_GOAL = 0.25
        local KEEPER_DELAYS = { 0.05, 0.10, 0.15, 0.20, 0.25, 0.30, 0.40, 0.50 }

        function DmcGoalkeeperEngine:_timingRootAt(body, t)
            local dy = body.airborne and math.max(
                body.floor - body.cf.Position.Y,
                body.velocity.Y * t - 0.5 * body.gravity * t * t
            ) or 0
            return body.cf + body.horizontal * t + Vector3.new(0, dy, 0)
        end

        function DmcGoalkeeperEngine:_timingPlayerContact(f, character, actor, points, limit)
            local M = self._M
            if character == f.character or not character.Parent
                or M.Motion.GetContext(character) ~= M.Motion.GetContext(f.character) then
                return nil
            end
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local root = type(M.Motion.GetQueryRoot) == "function" and M.Motion.GetQueryRoot(character)
                or character:FindFirstChild("HumanoidRootPart")
            if not humanoid or humanoid.Health <= 0 or not root or not root.Parent then
                return nil
            end
            local cf = M.Motion.GetCFrame(character)
            local velocity = M.Motion.GetVelocity(character) or root.AssemblyLinearVelocity
            if typeof(cf) ~= "CFrame" or not finiteVector(cf.Position) or not finiteVector(velocity) then
                return nil
            end

            local state = M.Controllers.GetHumanoidState(character, humanoid)
            local airborne = state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
            local floor = M.Grounding.GetStandingY(humanoid, root)
            if not finite(floor) then floor = cf.Position.Y end

            local body = {
                cf = cf,
                velocity = velocity,
                horizontal = flatVec(velocity),
                floor = floor,
                airborne = airborne,
                gravity = math.max(0, f.gravity),
            }
            local landing = airborne and self:_holdLandingTime({
                receiveAirborne = true,
                rootCF = cf,
                velocity = velocity,
                floorY = floor,
                gravity = body.gravity,
            }) or 0

            local groundBox = M.Hitboxes.ExtendToFeet(M.Hitboxes.Receive, humanoid, root)
            local airBox = airborne and M.Hitboxes.ExtendToFeet(M.Hitboxes.AirReceive, humanoid, root) or nil
            local initialBox = airBox or groundBox
            actor = actor or M.Actors.GetFromCharacter(character)
            local kicker = actor and finite(actor.UserId) and actor.UserId == f.lastKickerUserId
            local leavingKicker = kicker and M.Hitboxes.ContainsPoint({ CFrame = cf }, initialBox, points[1].p)

            local reach = initialBox.Size.Magnitude * 0.5 + initialBox.CFrameOffset.Position.Magnitude
            local endRoot = self:_timingRootAt(body, limit).Position
            local lowX, highX = math.min(cf.Position.X, endRoot.X) - reach, math.max(cf.Position.X, endRoot.X) + reach
            local lowZ, highZ = math.min(cf.Position.Z, endRoot.Z) - reach, math.max(cf.Position.Z, endRoot.Z) + reach
            local possible = false
            for i = 2, #points do
                local a, b = points[i - 1], points[i]
                if a.t >= limit then break end
                if math.max(a.p.X, b.p.X) >= lowX and math.min(a.p.X, b.p.X) <= highX
                    and math.max(a.p.Z, b.p.Z) >= lowZ and math.min(a.p.Z, b.p.Z) <= highZ then
                    possible = true
                    break
                end
            end
            if not possible then return nil end

            for i = 2, #points do
                local left, right = points[i - 1], points[i]
                if left.t >= limit then break end
                local start, stop = left.t, math.min(limit, right.t)
                while start < stop do
                    local inAir = airBox ~= nil and start < landing
                    local finish = inAir and math.min(stop, landing) or stop
                    local box = inAir and airBox or groundBox
                    local width = right.t - left.t
                    local a = left.p:Lerp(right.p, (start - left.t) / width)
                    local b = left.p:Lerp(right.p, (finish - left.t) / width)
                    local r0, r1 = self:_timingRootAt(body, start), self:_timingRootAt(body, finish)
                    if leavingKicker then
                        leavingKicker = M.Hitboxes.ContainsPoint({ CFrame = r1 }, box, b)
                    else
                        local alpha = M.Hitboxes.GetSegmentEnterAlpha({ CFrame = r1 }, box, a + r1.Position - r0.Position, b)
                        if finite(alpha) and alpha >= 0 and alpha <= 1 then
                            local time = start + (finish - start) * alpha
                            if time < limit and (not inAir or time < landing) then
                                return { character = character, time = time }
                            end
                        end
                    end
                    start = finish
                end
            end
            return nil
        end

        function DmcGoalkeeperEngine:_timingFindContact(f, plan, points)
            local M = self._M
            local limit = math.min(
                KEEPER_FORECAST_SECONDS,
                plan.contact.time - KEEPER_ORDER_MARGIN,
                f.eta - self._Config.GoalMarginSeconds
            )
            if limit <= 0 or M.Motion.GetContext(f.character) == nil then return nil end
            local seen, best = {}, nil
            local function add(character, actor)
                if not character or character == f.character or seen[character] then return end
                seen[character] = true
                local ok, hit = pcall(self._timingPlayerContact, self, f, character, actor, points,
                    best and math.min(limit, best.time) or limit)
                if ok and hit then
                    best = hit
                elseif not ok then
                    self._S.keeperTimingErrors = (self._S.keeperTimingErrors or 0) + 1
                    self._S.keeperTimingError = tostring(hit)
                end
            end
            if Players then
                for _, player in ipairs(Players:GetPlayers()) do add(player.Character, player) end
            end
            local characters = workspace:FindFirstChild("Characters")
            local function addChildren(container)
                if not container then return end
                for _, child in ipairs(container:GetChildren()) do
                    if child:IsA("Model") then add(child) end
                end
            end
            addChildren(characters)
            addChildren(characters and characters:FindFirstChild("Players"))
            addChildren(characters and characters:FindFirstChild("NPCs"))
            return best
        end

        function DmcGoalkeeperEngine:_timingSameWindow(f, window)
            return window and window.character == f.character and window.root == f.root
                and window.ballId == f.ballId and window.flightKey == f.flightKey and window.world == f.world
                and window.goal == f.context.goal and window.team == f.context.team
                and self:_sameTrajectory(window.trajectory, f.sourceTrajectory)
        end

        function DmcGoalkeeperEngine:_timingRefine(f, immediate, points)
            if not self:_timingSameWindow(f, self._S.keeperWait) then self._S.keeperWait = nil end
            self._S.keeperContact = nil
            if not immediate or immediate.kind ~= "DIVE" or immediate.delay ~= 0 then return immediate end

            local reserve = KEEPER_LAUNCH_RESERVE
            local clock = math.max(f.readClock, os.clock())
            if f.eta <= KEEPER_URGENT_GOAL or immediate.contact.time <= reserve
                or (self._S.keeperWait and clock >= self._S.keeperWait.deadline - KEEPER_MIN_WAIT) then
                return immediate
            end

            local hit = self:_timingFindContact(f, immediate, points)
            self._S.keeperContact = hit
            if not hit then return immediate end

            local latest, candidates = nil, {}
            local minimumClearance = math.min(0.12, immediate.contact.clearance)
            for _, delay in ipairs(KEEPER_DELAYS) do
                if delay < f.eta - self._Config.GoalMarginSeconds - reserve then
                    self._S.delayedPlansChecked = (self._S.delayedPlansChecked or 0) + 1
                    local candidate = self:_evaluateDive(f, "DIVE", delay, immediate.name, points)
                    if candidate and candidate.contact.clearance >= minimumClearance then
                        candidates[#candidates + 1] = candidate
                        latest = candidate
                    end
                end
            end
            if not latest then return immediate end

            local safeDelay = latest.delay - reserve
            if self._S.keeperWait then
                safeDelay = math.min(safeDelay, self._S.keeperWait.deadline - f.readClock)
            end
            if safeDelay <= KEEPER_MIN_WAIT or safeDelay <= clock - f.readClock then
                return immediate
            end

            self._S.delayedPlansChecked = (self._S.delayedPlansChecked or 0) + 1
            local selected = self:_evaluateDive(f, "DIVE", safeDelay, immediate.name, points)
            if not selected or selected.contact.clearance < minimumClearance then
                selected = nil
                for i = #candidates, 1, -1 do
                    if candidates[i].delay <= safeDelay + 0.000001 then
                        selected = candidates[i]
                        break
                    end
                end
            end
            if not selected or selected.delay <= KEEPER_MIN_WAIT or selected.delay <= clock - f.readClock then
                return immediate
            end

            local deadline = f.readClock + selected.delay
            if deadline <= os.clock() + KEEPER_MIN_WAIT then return immediate end
            if not self._S.keeperWait then
                self._S.keeperWait = {
                    character = f.character,
                    root = f.root,
                    ballId = f.ballId,
                    flightKey = f.flightKey,
                    world = f.world,
                    goal = f.context.goal,
                    team = f.context.team,
                    trajectory = f.sourceTrajectory,
                    deadline = deadline,
                }
                self._S.keeperWaits = (self._S.keeperWaits or 0) + 1
            else
                self._S.keeperWait.deadline = math.min(self._S.keeperWait.deadline, deadline)
            end
            selected.waitForContact = true
            return selected
        end

        function DmcGoalkeeperEngine:_timingProtect(f, plan, points)
            local ok, result = pcall(self._timingRefine, self, f, plan, points)
            if ok then return result end
            self._S.keeperTimingErrors = (self._S.keeperTimingErrors or 0) + 1
            self._S.keeperTimingError = tostring(result)
            return plan
        end

        function DmcGoalkeeperEngine:_planSave(f)
            local began = os.clock()
            self._S.immediatePlansChecked = 0
            self._S.delayedPlansChecked = 0

            local function finish(plan, reason)
                self._S.plannerMilliseconds = (os.clock() - began) * 1000
                self._S.lastPlanReason = reason or (plan and plan.kind) or "NO PRE-GOAL CONTACT"
                return plan, reason
            end

            local horizon = math.min(self._Config.PredictionHorizon, f.eta - self._Config.GoalMarginSeconds)
            if horizon <= 0.0001 then
                return finish(nil, "TOO LATE")
            end

            local points = self:_sampleFlight(f, horizon)
            local hold = { kind = "HOLD", delay = 0 }
            local holdFrame = f
            if self._S.ownedMove then
                holdFrame = table.clone(f)
                holdFrame.movementVelocity = Vector3.zero
            end

            local holdContact = self:_inspectPath(holdFrame, hold, points, true)
            if holdContact then
                hold.contact = holdContact
                hold.score = actionCost(hold, holdContact)
                return finish(hold)
            end

            if self._S.jump and not self._Config.JumpThenDive then
                return finish(nil, "JUMP ONLY / RECOVERY")
            end

            local candidates = {}
            local jumpAvailable = self._Config.HighBallJumps
                and not self._S.jump
                and f.landed
                and os.clock() >= self._S.nextJumpAt
                and f.jumpSpeed > 0

            if jumpAvailable then
                local jump = { kind = "JUMP", delay = 0, queueDelay = self._S.queueEstimate }
                local hit = self:_inspectPath(f, jump, points, true)
                if hit then
                    jump.contact = hit
                    jump.score = actionCost(jump, hit)
                    candidates[#candidates + 1] = jump
                end
            end

            if not self:_divePathMayReach(f, points, horizon) then
                local plan = choosePlan(candidates)
                return finish(plan, not plan and "OUTSIDE DIVE REACH" or nil)
            end

            local directions = self:_allowedDirections(f)
            for _, name in ipairs(directions) do
                self._S.immediatePlansChecked = self._S.immediatePlansChecked + 1
                local plan = self:_evaluateDive(f, "DIVE", 0, name, points, nil)
                if plan then
                    candidates[#candidates + 1] = plan
                end
            end

            if #candidates > 0 then
                return finish(self:_timingProtect(f, choosePlan(candidates), points))
            end

            local possible = {}
            local function consider(kind, delay, name)
                if delay >= horizon - 0.005 then return end
                local plan = self:_makeDive(f, kind, delay, name)
                local raw = self:_inspectPath(f, plan, points, false)
                if raw then
                    plan.rawMiss = raw.miss
                    plan.rawContact = raw
                    possible[#possible + 1] = plan
                end
            end

            for _, name in ipairs(directions) do
                for _, delay in ipairs({ 0.05, 0.10, 0.20, 0.30 }) do
                    consider("DIVE", delay, name)
                end
                if jumpAvailable and self._Config.JumpThenDive then
                    for _, age in ipairs({ 0.10, 0.18, 0.26 }) do
                        consider("JUMP_DIVE", self._S.queueEstimate + age, name)
                    end
                end
            end

            table.sort(possible, function(a, b)
                local av = a.rawMiss + (a.kind == "JUMP_DIVE" and 0.10 or 0) + a.delay * 0.2
                local bv = b.rawMiss + (b.kind == "JUMP_DIVE" and 0.10 or 0) + b.delay * 0.2
                if av ~= bv then return av < bv end
                return a.name < b.name
            end)

            local budgetHit = false
            for _, candidate in ipairs(possible) do
                if self._S.delayedPlansChecked >= self._Config.MaxFinalCandidates then
                    budgetHit = true
                    break
                end
                self._S.delayedPlansChecked = self._S.delayedPlansChecked + 1
                local plan = self:_evaluateDive(f, candidate.kind, candidate.delay, candidate.name, points, candidate)
                if plan then
                    candidates[#candidates + 1] = plan
                end
            end

            if #candidates > 0 then
                return finish(choosePlan(candidates))
            end

            return finish(nil, budgetHit and "NO CONTACT / SEARCH LIMIT" or "NO PRE-GOAL CONTACT")
        end

        function DmcGoalkeeperEngine:_requestJump(f, plan)
            local M = self._M
            if not self._Config.HighBallJumps then return false end
            if plan.kind == "JUMP_DIVE" and not self._Config.JumpThenDive then return false end
            if not self:_authorizedFrame(f) or self:_manualJumpHeld() then return false end

            if self._S.ownedMove then
                self:_releaseMove(true)
                self._S.nextPlanAt = 0
                self:_status("SETTLING FOR JUMP", "Rechecking position after walking")
                return false
            end

            local fresh = self:_snapshot(f.character, f.root, f.humanoid)
            if fresh and not self:_sameTrajectory(f.sourceTrajectory, fresh.sourceTrajectory) then
                self._S.lastFrame = nil
                self._S.nextPlanAt = 0
                self:_status("REPLAN JUMP", "Trajectory changed before launch")
                return false
            end

            if not fresh or not fresh.eta or fresh.eta <= 0 or fresh.flightKey ~= f.flightKey
                or fresh.context.goal ~= f.context.goal or fresh.context.team ~= f.context.team
                or not fresh.landed or fresh.jumpSpeed <= 0 or self._S.jump or os.clock() < self._S.nextJumpAt then
                return false
            end

            local recheck
            if plan.kind == "JUMP_DIVE" then
                recheck = self:_makeDive(fresh, "JUMP_DIVE", plan.delay, plan.name)
                if plan.useAssist then
                    recheck.assist = self:_prepareAssist(fresh, recheck)
                end
            else
                recheck = { kind = "JUMP", delay = 0, queueDelay = self._S.queueEstimate }
            end

            local horizon = math.min(self._Config.PredictionHorizon, fresh.eta - self._Config.GoalMarginSeconds)
            if horizon <= 0.0001 then return false end
            local hit = self:_inspectPath(fresh, recheck, self:_sampleFlight(fresh, horizon), true)
            if not hit then
                self:_status("REPLAN JUMP", "No modeled pre-goal contact")
                return false
            end

            f, plan = fresh, recheck
            plan.contact = hit

            local reader = M.Controllers.CreateNativeJumpImpulseReader
                and M.Controllers.CreateNativeJumpImpulseReader(f.character) or nil

            if not self._Config.HighBallJumps or (plan.kind == "JUMP_DIVE" and not self._Config.JumpThenDive) then
                return false
            end
            if not self:_authorizedFrame(f) or self:_blocked(f.character, f.root) or self:_manualJumpHeld()
                or self._S.jump or os.clock() < self._S.nextJumpAt or not M.Controllers.IsLanded(f.character, f.humanoid) then
                return false
            end

            local jumpOK, requested = pcall(M.Movement.Jump)
            self._S.nextJumpAt = os.clock() + self._Config.JumpRetrySeconds

            if not jumpOK or not requested then
                if not self:_manualJumpHeld() then
                    pcall(M.Movement.ReleaseJump)
                end
                self:_status("JUMP REFUSED", "Existing jump state or input block")
                return false
            end

            self._S.jump = {
                phase = "QUEUED",
                requested = os.clock(),
                reader = reader,
                character = f.character,
                root = f.root,
                initialY = f.root.Position.Y,
                flightKey = f.flightKey,
                latch = true,
                planned = plan.kind,
            }
            self:_recordRequest("JUMP", f)
            self._S.pending = { kind = "JUMP", at = os.clock(), ballId = f.ballId, flight = f.flightKey }
            self:_status("JUMP QUEUED", "Waiting for actual takeoff")
            return true
        end

        function DmcGoalkeeperEngine:_updateJump(character, root, humanoid)
            local j = self._S.jump
            if not j then return false end
            if j.character ~= character or not root.Parent then
                self:_releaseJumpLatch()
                self._S.jump = nil
                return false
            end

            if j.phase == "QUEUED" then
                local impulse
                if j.reader then
                    impulse = j.reader()
                else
                    impulse = root.AssemblyLinearVelocity.Y > 1
                        and root.Position.Y > j.initialY + 0.035
                        and not self._M.Controllers.IsLanded(character, humanoid)
                end
                if impulse then
                    j.phase = "AIRBORNE"
                    j.launched = os.clock()
                    local observedDelay = math.max(0, j.launched - j.requested)
                    local boundedDelay = math.clamp(observedDelay, 0.015, 0.20)
                    self._S.queueEstimate = self._S.queueEstimate * 0.7 + boundedDelay * 0.3
                    self:_releaseJumpLatch()
                elseif (j.reader and impulse == nil) or (os.clock() - j.requested > self._Config.JumpQueueTimeout) then
                    self:_cancelOwnedJumpQueue()
                    self:_status("JUMP NOT LAUNCHED", "No dive started")
                end
                return true
            end

            if self._M.Controllers.IsLanded(character, humanoid) then
                self:_releaseJumpLatch()
                self._S.jump = nil
            end
            return false
        end

        function DmcGoalkeeperEngine:_confirmHold(f)
            if not self:_authorizedFrame(f) then return false end
            self._S.allowPositioning = false
            if self._S.ownedMove then
                local released = self:_releaseMove(true)
                self._S.lastFrame = nil
                self._S.nextPlanAt = 0
                if released == "STOPPED" then
                    self._S.holdStops = self._S.holdStops + 1
                    self:_status("RECHECK HOLD", "Own movement stopped; waiting for fresh update")
                    return false
                end
            end

            local fresh = self:_snapshot(f.character, f.root, f.humanoid)
            if not fresh or not finite(fresh.eta) or fresh.eta <= 0 or fresh.flightKey ~= f.flightKey
                or fresh.root ~= f.root or fresh.context.goal ~= f.context.goal then
                self._S.lastFrame = nil
                self._S.nextPlanAt = 0
                self:_status("REPLAN HOLD", "Ball, role, or goal state changed")
                return false
            end
            if not self:_authorizedFrame(fresh) or self:_blocked(fresh.character, fresh.root) then
                return false
            end

            self._S.holdRechecks = self._S.holdRechecks + 1
            local horizon = math.min(self._Config.PredictionHorizon, fresh.eta - self._Config.GoalMarginSeconds)
            local hit
            if horizon > 0.0001 then
                hit = self:_inspectPath(fresh, { kind = "HOLD", delay = 0 }, self:_sampleFlight(fresh, horizon), true)
            end
            if not hit then
                self._S.holdRecheckMisses = self._S.holdRecheckMisses + 1
                self._S.lastFrame = nil
                self._S.nextPlanAt = 0
                self:_status("REPLAN HOLD", "Retained movement no longer predicts contact")
                return false
            end

            self:_trackPlanWindow(fresh, { kind = "HOLD", contact = hit })
            fresh.plannerAnchor = os.clock()
            self._S.lastFrame = fresh
            self._S.nextPlanAt = math.min(self._S.nextPlanAt, self:_plannerDeadline(fresh))
            self:_status("HOLD", string.format("Receive in %.3fs", hit.time))
            return true
        end

        function DmcGoalkeeperEngine:_queuedJumpMustCancel(ball)
            local jump = self._S.jump
            if not jump or jump.phase ~= "QUEUED" then return false end
            return not self._Config.HighBallJumps
                or (jump.planned == "JUMP_DIVE" and not self._Config.JumpThenDive)
                or not self._S.focused
                or self:_isUiBusy()
                or UserInputService:GetFocusedTextBox() ~= nil
                or os.clock() < self._S.manualActionUntil
                or (ball ~= nil and (ball.phase ~= "MOVEMENT" or jump.flightKey ~= ball.flightKey))
        end

        function DmcGoalkeeperEngine:ReleaseOwnedState(allowWrite)
            local S = self._S
            local M = self._M
            local failures = {}

            local function attempt(label, fn, ...)
                local ok, result = pcall(fn, ...)
                if not ok or result == false then
                    failures[#failures + 1] = label .. ": " .. tostring(result)
                    self:_report(label, result)
                end
            end

            if M then
                attempt("OWN POSITION RELEASE", self._invalidateFrame, self, allowWrite)
            else
                S.lastFrame = nil
                S.allowPositioning = false
                S.ownedMove = nil
                S.moveCharacter = nil
            end

            if S.jump and S.jump.phase == "QUEUED" then
                attempt("OWN JUMP CANCEL", function()
                    local j = S.jump
                    if not j or j.phase ~= "QUEUED" then return true end
                    local impulse
                    if j.reader then
                        impulse = j.reader()
                    else
                        local root, character = j.root, j.character
                        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                        impulse = root and root.Parent and humanoid and finite(j.initialY)
                            and root.AssemblyLinearVelocity.Y > 1 and root.Position.Y > j.initialY + 0.035
                            and M and not M.Controllers.IsLanded(character, humanoid)
                    end
                    if S.jump ~= j then return true end
                    if impulse then
                        j.phase = "AIRBORNE"
                        j.launched = os.clock()
                        return true
                    end
                    return self:_cancelOwnedJumpQueue()
                end)
            end
            attempt("OWN JUMP RELEASE", self._releaseJumpLatch, self)

            if S.jump and S.jump.phase ~= "QUEUED" and not S.jump.latch then
                S.jump = nil
            end

            for lease in pairs(S.retiredMotions) do
                attempt("OWN MOTION RETRY", self._releaseMotionController, self, lease)
            end
            for _, lease in pairs(S.retiredLocks) do
                attempt("OWN LOCK RETRY", self._releaseMotionLock, self, lease)
            end
            if S.motionLease then
                attempt("OWN MOTION RELEASE", self._finishMotion, self, true)
            end

            if S.jumpBlockOwned and M then
                local ok, result = pcall(M.Movement.SetJumpStateBlocked, S.moveLock .. ".Queue", false)
                S.jumpBlockOwned = not (ok and result ~= false)
                if S.jumpBlockOwned then
                    failures[#failures + 1] = "OWN JUMP BLOCK RELEASE: " .. tostring(result)
                end
            end

            S.currentContext = nil
            S.pending = nil
            S.lastFollowupBlock = nil
            S.wasKeeper = false
            return #failures == 0, table.concat(failures, "; ")
        end

        function DmcGoalkeeperEngine:_hasOwnedState()
            local S = self._S
            return S.wasKeeper or S.motionLease ~= nil or S.jump ~= nil or S.ownedMove ~= nil
                or S.jumpBlockOwned or next(S.retiredLocks) ~= nil or next(S.retiredMotions) ~= nil
        end

        function DmcGoalkeeperEngine:_requestDive(f, plan, ignoreManualCheck)
            local M = self._M
            if not ignoreManualCheck and not self:_authorizedFrame(f) then return false end
            if plan.kind ~= "DIVE" or plan.delay ~= 0 then return false end

            if self._S.jump and not self._Config.JumpThenDive then
                if self._S.lastFollowupBlock ~= self._S.jump then
                    self._S.lastFollowupBlock = self._S.jump
                    self._S.followupBlocks = self._S.followupBlocks + 1
                end
                self:_status("JUMP ONLY / RECOVERY", "Automatic follow-up dives disabled")
                return false
            end

            if os.clock() - f.readClock > 0.09 then
                self:_status("REPLAN", "Planner sample expired")
                return false
            end

            if self._S.jump and (self._S.jump.phase ~= "AIRBORNE"
                or os.clock() - self._S.jump.launched < self._Config.JumpDiveMinimumAge) then
                return false
            end

            local reason = self:_blocked(f.character, f.root)
            if reason or os.clock() < self._S.nextActionAt then return false end

            self:_releaseMove(true)
            local fresh = self:_snapshot(f.character, f.root, f.humanoid)
            if fresh and not self:_sameTrajectory(f.sourceTrajectory, fresh.sourceTrajectory) then
                self._S.lastFrame = nil
                self._S.nextPlanAt = 0
                self:_status("REPLAN", "Trajectory changed before launch")
                return false
            end
            if not fresh or not fresh.eta or fresh.flightKey ~= f.flightKey
                or fresh.context.goal ~= f.context.goal or fresh.context.team ~= f.context.team then
                return false
            end

            local commit = self:_makeDive(fresh, "DIVE", 0, plan.name)
            if plan.useAssist then
                commit.assist = self:_prepareAssist(fresh, commit)
            end

            local horizon = math.min(M.Dive.Constants.HitboxCurveSeconds, fresh.eta - self._Config.GoalMarginSeconds)
            if horizon <= 0.0001 then return false end
            local flight = self:_sampleFlight(fresh, horizon)
            local hit = self:_inspectPath(fresh, commit, flight, true)
            if not hit and commit.assist then
                commit.assist = nil
                hit = self:_inspectPath(fresh, commit, flight, true)
            end
            if not hit then
                self:_status("REPLAN", "Final assisted motion has no contact")
                return false
            end

            commit.contact = hit
            if not ignoreManualCheck then
                local timed = self:_timingProtect(fresh, commit, flight)
                if timed.delay > 0 then
                    self._S.lastFrame = fresh
                    self:_trackPlanWindow(fresh, timed)
                    self._S.nextPlanAt = self:_plannerDeadline(fresh)
                    self._S.allowPositioning = true
                    self:_status("TIMING DIVE " .. timed.name, "Rechecking receiver/blocker")
                    return false
                end
            end

            if os.clock() - fresh.readClock > 0.09 then
                self._S.nextPlanAt = 0
                self:_status("REPLAN", "Final contact sample expired")
                return false
            end

            local exclusions = { fresh.character }
            local renderedBall = M.Renderer.GetBall()
            if renderedBall then table.insert(exclusions, renderedBall) end

            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = exclusions
            params.RespectCanCollide = true

            local targetCF = self:_diveRoot(fresh, commit, hit.time)
            local travel = targetCF.Position - fresh.root.Position
            if travel.Magnitude > 0.05 and workspace:Raycast(fresh.root.Position, travel, params) then
                self:_status("PATH BLOCKED", "No forced dive")
                return false
            end

            if (not ignoreManualCheck and not self:_authorizedFrame(fresh)) or self._S.motionLease then
                return false
            end
            if self._S.jump and not self._Config.JumpThenDive then return false end

            self._S.nextLeaseId = self._S.nextLeaseId + 1
            local lease = {
                id = self._S.nextLeaseId,
                character = fresh.character,
                root = fresh.root,
                lockName = self._S.moveLock .. "." .. tostring(self._S.nextLeaseId),
                lockHeld = false,
                controller = nil,
                closed = false,
                deadline = os.clock() + M.Dive.Constants.DurationSeconds + 2,
            }
            self._S.motionLease = lease

            local controller, sentActionId, request
            local sendFailed = false
            self._S.nextActionAt = os.clock() + M.Dive.Constants.RepeatDelaySeconds

            local ok, err = pcall(function()
                lease.lockHeld = true
                M.Movement.LockMovement(lease.lockName)
                self._S.ownLockAcquires = self._S.ownLockAcquires + 1

                controller = M.Dive.Run(
                    fresh.root,
                    fresh.humanoid,
                    commit.choice,
                    function() return commit.basis end,
                    {
                        Assist = commit.assist,
                        StartedAt = fresh.at,
                        Finish = function(_, finished)
                            if self._S.motionLease == lease and (not lease.controller or lease.controller == finished) then
                                self:_finishMotion(false, lease)
                            end
                        end,
                    }
                )
                assert(controller, "Dive controller refused to start")
                assert(self._S.motionLease == lease and not lease.closed, "Dive completed before registration")
                lease.controller = controller
                self._S.controller = controller

                if not ignoreManualCheck then
                    assert(self:_authorizedFrame(fresh), "Action canceled before send")
                end

                local motion = assert(M.Dive.GetMotionSample(fresh.root), "Missing motion sample")
                local command = M.Actions.GoalkeeperDive({
                    AimDirection = commit.direction,
                    DirectionName = commit.name,
                    DiveMotion = motion,
                    ShotTime = fresh.at,
                })

                request = { kind = "DIVE", command = command, at = os.clock(), ballId = fresh.ballId, flight = fresh.flightKey }
                self._S.pending = request

                local sent, result = pcall(M.Protocol.Send, command)
                if not sent then
                    sendFailed = true
                    error("Native action sender failed: " .. tostring(result), 0)
                end
                if not finite(result) or command.ActionId ~= result then
                    sendFailed = true
                    error("Native action sender returned unexpected action ID", 0)
                end

                sentActionId = result
                request.id = result
                self:_recordRequest("DIVE", fresh)

                if self._S.motionLease == lease and not lease.closed and M.Presentation and type(M.Presentation.Play) == "function" then
                    pcall(M.Presentation.Play, fresh.character, commit.name, fresh.at)
                end
            end)

            self._S.nextActionAt = math.max(self._S.nextActionAt, os.clock() + (ok and M.Dive.Constants.RepeatDelaySeconds or 0.4))

            if not ok then
                local registered = lease.controller ~= nil
                self:_finishMotion(true, lease)
                if controller and not registered then pcall(controller.Cancel) end
                if self._S.pending == request then self._S.pending = nil end
                if sendFailed then
                    self._S.transportError = tostring(err)
                    self._store:Set("Goalkeeper.AutoDive", false)
                    self:ReleaseOwnedState(true)
                    self:_status("OFF", "Native sender failed; auto save disabled")
                else
                    self:_status("DIVE ERROR", tostring(err))
                end
                return false
            end

            self:_releaseJumpLatch()
            self._S.jump = nil
            self._S.lastAdvice = {
                DirectionName = commit.name,
                WorldDirection = commit.direction,
                OffsetSeconds = hit.time,
                AssistActive = commit.assist ~= nil,
                IsLegalHeight = true,
                MissDistance = 0,
                NeedsJump = false,
            }

            if self._S.pending == request then
                self:_status("DIVE SENT " .. commit.name, string.format("contact %.3fs / goal %.3fs (id %.0f)", hit.time, fresh.eta, sentActionId or 0))
            end
            return true
        end

        function DmcGoalkeeperEngine:_position(f, dt)
            local M = self._M
            if not self._S.allowPositioning or not self._Config.PositionAssist then
                self:_releaseMove(true)
                return
            end
            if self._S.jump or self._S.controller then
                self:_releaseMove(false)
                return
            end
            if self._Config.RespectManualMovement and self:_inputActive() then
                self._S.manualUntil = os.clock() + self._Config.ManualReleaseGrace
                self:_releaseMove(false)
                return
            end
            if os.clock() < self._S.manualUntil then
                self:_releaseMove(true)
                return
            end
            if os.clock() - f.readClock >= self._Config.CachedFrameMaxAge then
                self:_releaseMove(true)
                return
            end
            if self:_blocked(f.character, f.root) then
                self:_releaseMove(false)
                return
            end
            if not M.Controllers.IsLanded(f.character, f.humanoid) then
                self:_releaseMove(false)
                return
            end

            local remaining = f.eta and (f.eta - math.max(0, os.clock() - f.readClock)) or nil
            local threat = remaining ~= nil and remaining > 0 and f.goalPosition ~= nil
            local coverage = f.isCoverage == true

            if coverage and not self._Config.PreShotCoverage then
                self:_releaseMove(true)
                return
            end
            if not coverage and not threat and self._Config.PositionMode == "THREATS" then
                self:_releaseMove(true)
                return
            end
            if f.eta and not threat then
                self:_releaseMove(true)
                return
            end

            local c = f.context
            local origin = c.goal.Position
            local depth = self._Config.HomeDepth
            local ballOffset = f.state.Position - origin
            local halfWidth = math.max(0.5, self:_goalHalfWidth(c) - 2)
            local lateral = ballOffset:Dot(c.right) * depth / math.max(depth, ballOffset:Dot(c.forward))

            if threat then
                local crossing = (f.goalPosition - origin):Dot(c.right)
                local current = (f.root.Position - origin):Dot(c.right)
                lateral = math.clamp(current, crossing - self._Config.SafeLateralReach, crossing + self._Config.SafeLateralReach)
                if f.state.Position.Y - f.root.Position.Y > 5 then
                    depth = math.max(3.5, depth - 2.5)
                end
            end

            lateral = math.clamp(lateral, -halfWidth, halfWidth)
            local goalTarget = coverage and f.coverageTarget or (origin + c.forward * depth + c.right * lateral)
            local key = (coverage and "COVER:" or "SHOT:") .. tostring(c.goal) .. ":" .. f.flightKey .. ":" .. self._Config.PositionMode

            if self._S.positionKey ~= key then
                self:_resetPositionTarget()
                self._S.positionKey = key
                self._S.positionTarget = goalTarget
            elseif flatVec(goalTarget - self._S.positionTarget).Magnitude > self._Config.TargetChangeDeadzone then
                local response = math.max(0.01, self._Config.TargetResponseSeconds)
                local alpha = (threat and remaining < 0.35) and 1 or (1 - math.exp(-math.clamp(dt, 0, 0.10) / response))
                self._S.positionTarget = self._S.positionTarget:Lerp(goalTarget, alpha)
            end

            local errorVector = flatVec(self._S.positionTarget - f.root.Position)
            local startRadius = coverage and self._Config.CoverageStartRadius
                or (threat and self._Config.PositionStartDeadzone or self._Config.HomeRadius)
            local stopRadius = coverage and self._Config.CoverageStopRadius
                or (threat and self._Config.PositionDeadzone or self._Config.HomeStopRadius)
            startRadius = math.max(startRadius, stopRadius + 0.05)

            local distance = errorVector.Magnitude
            local settleRadius = coverage
                and (stopRadius + math.min(0.15, (startRadius - stopRadius) * 0.5))
                or stopRadius

            if self._S.positionActive then
                if distance <= settleRadius then
                    self:_releaseMove(true)
                    return
                end
            elseif distance < startRadius then
                if self._S.ownedMove then
                    self:_releaseMove(true)
                end
                return
            else
                self._S.positionActive = true
                self._S.positionChangedAt = os.clock()
            end

            local depthError = errorVector:Dot(c.forward)
            local sideError = errorVector:Dot(c.right)
            local vector = errorVector

            if not coverage and (not threat or remaining > 1.3) then
                if math.abs(depthError) > 1.4 then
                    vector = c.forward * depthError + c.right * sideError * 0.2
                elseif math.abs(sideError) > stopRadius then
                    vector = c.right * sideError
                else
                    vector = c.forward * depthError
                end
            elseif not coverage and remaining > 0.65 then
                vector = c.forward * depthError * 0.6 + c.right * sideError
            end

            if vector.Magnitude < 0.05 then
                self:_releaseMove(true)
                return
            end

            local scale = math.clamp((distance - stopRadius) / 3, 0, 1)
            local desired = vector.Unit * scale
            if self._S.ownedMove then
                local old = self._S.ownedMove
                if old.Magnitude > 0.001 and old:Dot(desired) < 0 then
                    old = Vector3.zero
                end
                desired = old:Lerp(desired, 1 - math.exp(-math.clamp(dt, 0, 0.10) / math.max(0.01, self._Config.PositionResponseSeconds)))
            end

            if desired.Magnitude < 0.005 then
                self:_releaseMove(true)
                return
            end

            if coverage then
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = { f.character }
                params.RespectCanCollide = true
                local probe = desired.Unit * math.min(distance, 3)
                local shoulder = c.right * math.max(0.5, f.root.Size.X * 0.4)
                for _, shift in ipairs({ Vector3.zero, shoulder, -shoulder }) do
                    if workspace:Raycast(f.root.Position + shift, probe, params) then
                        self:_releaseMove(true)
                        self._S.allowPositioning = false
                        self:_status("COVERAGE BLOCKED", "Walking path obstructed")
                        return
                    end
                end
                self._S.coverageWrites = self._S.coverageWrites + 1
            end

            M.Controllers.SetMoveCommand(f.character, desired)
            self._S.ownedMove = desired
            self._S.moveCharacter = f.character
            self._S.positionWrites = self._S.positionWrites + 1
        end

        function DmcGoalkeeperEngine:_pendingActionId()
            local pending = self._S.pending
            if not pending then return nil end
            return pending.id or (pending.command and pending.command.ActionId)
        end

        --====================================================================
        -- CLOSE-RANGE RUSH
        --====================================================================
        function DmcGoalkeeperEngine:_rushSnapshot(character, root, humanoid)
            local M = self._M
            local Rush = self._Rush
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            if not self._Config.CloseRangeRush or self._S.jump or self._S.motionLease or self._S.controller then
                return nil
            end
            if not self:_authorizedFrame({ character = character, humanoid = humanoid }) then
                return nil
            end
            if self:_inputActive() or self:_manualJumpHeld() or os.clock() < self._S.manualUntil then
                return nil
            end
            if os.clock() < self._S.nextActionAt or self:_blocked(character, root) then
                return nil
            end
            if not M.Role.IsGoalkeeper() or not M.Controllers.IsLanded(character, humanoid) then
                return nil
            end

            local ball = self:_readBall()
            if ball.phase ~= "OWNED" or not finite(ball.owner) or (lp and ball.owner == lp.UserId) then
                return nil
            end

            local actor = M.Actors.GetByUserId(ball.owner)
            local target = actor and M.Actors.GetCharacter(actor)
            local targetRoot = target and target:FindFirstChild("HumanoidRootPart")
            local targetHumanoid = target and target:FindFirstChildOfClass("Humanoid")
            if not targetRoot or not targetHumanoid or targetHumanoid.Health <= 0 then
                return nil
            end

            local ownTeam = lp and M.Teams.GetActorTeamName(lp)
            local otherTeam = M.Teams.GetActorTeamName(actor)
            if ownTeam == nil or otherTeam == nil or ownTeam == otherTeam then
                return nil
            end
            if M.Match.IsGoalkeeperCharacter(target) or not M.Controllers.IsLanded(target, targetHumanoid) then
                return nil
            end

            local context = self:_contextFor(root)
            if not context then return nil end

            local targetPosition = M.Motion.GetPosition(target)
            local velocity = M.Motion.GetVelocity(target)
            local ballPosition = M.Renderer.GetPosition()
            if not finiteVector(targetPosition) or not finiteVector(velocity) or not finiteVector(ballPosition) then
                return nil
            end
            if (ballPosition - targetPosition).Magnitude > 7 or math.abs(velocity.Y) > 6 then
                return nil
            end

            velocity = flatVec(velocity)
            local offset = flatVec(targetPosition - root.Position)
            local distance = offset.Magnitude
            if distance < 0.25 or distance > Rush.Range then
                return nil
            end

            local goalPosition = context.goal.Position
            local keeperDepth = (root.Position - goalPosition):Dot(context.forward)
            local targetDepth = (targetPosition - goalPosition):Dot(context.forward)
            local halfWidth = self:_goalHalfWidth(context)

            if keeperDepth < 0 or keeperDepth > Rush.GoalDepth then return nil end
            if targetDepth < keeperDepth - 1 or targetDepth > Rush.GoalDepth or targetDepth < 0 then return nil end
            if math.abs((targetPosition - goalPosition):Dot(context.right)) > halfWidth + 2 then return nil end
            if velocity:Dot(context.forward) > 2 then return nil end

            local closing = -velocity:Dot(offset.Unit)
            local goalDirection = unitVec(goalPosition - targetPosition)
            local facingGoal = unitVec(targetRoot.CFrame.LookVector):Dot(goalDirection) > 0.40
            if distance > 6 and closing < 1 and not facingGoal then return nil end

            local floorY = M.Grounding.GetStandingY(humanoid, root)
            if not finite(floorY) then return nil end
            local camera = workspace.CurrentCamera
            local cameraCF = camera and camera.CFrame or root.CFrame

            return {
                character = character,
                root = root,
                humanoid = humanoid,
                rootCF = root.CFrame,
                floorY = floorY,
                context = context,
                target = target,
                owner = ball.owner,
                ballId = ball.ballId,
                ballPosition = ballPosition,
                targetPosition = targetPosition,
                targetVelocity = velocity,
                cameraCF = cameraCF,
                readClock = os.clock(),
                halfWidth = halfWidth,
            }
        end

        function DmcGoalkeeperEngine:_rushDirectionAllowed(direction, context)
            local forward = direction:Dot(context.forward)
            local right = direction:Dot(context.right)
            if forward < -0.20 then return false end
            local filter = self._Config.DiveFilter
            if filter == "FORWARD" then return forward > 0.90
            elseif filter == "LEFT" then return right < -0.35
            elseif filter == "RIGHT" then return right > 0.35
            elseif filter == "SIDES" then return math.abs(right) > 0.35
            end
            return true
        end

        function DmcGoalkeeperEngine:_rushContact(f, plan)
            local M = self._M
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local horizon = math.min(self._Rush.ContactHorizon, M.Dive.Constants.HitboxCurveSeconds)
            local box = M.Hitboxes.AirReceive
            local previousTime, previousBall, previousRoot = 0, f.ballPosition, f.rootCF
            local time = 0

            while time < horizon - 0.000001 do
                time = math.min(horizon, time + 0.01)
                local ballPosition = f.ballPosition + f.targetVelocity * time
                local rootCF = self:_diveRoot(f, plan, time)
                local hit = lp and M.Contacts.FindDiveSaveContact(lp, previousBall, ballPosition, {
                    StartRootCFrame = previousRoot,
                    EndRootCFrame = rootCF,
                    BallRadius = M.Physics.BallRadius,
                })
                local coreAlpha = M.Hitboxes.GetSegmentEnterAlpha(
                    { CFrame = rootCF },
                    box,
                    previousBall + rootCF.Position - previousRoot.Position,
                    ballPosition
                )
                if hit and coreAlpha then
                    local contactTime = previousTime + (time - previousTime) * math.max(hit.Alpha, coreAlpha)
                    if contactTime >= 0.03 then return contactTime end
                end
                previousTime, previousBall, previousRoot = time, ballPosition, rootCF
            end
            return nil
        end

        function DmcGoalkeeperEngine:_rushPathClear(f, plan)
            local M = self._M
            local exclusions = { f.character, f.target }
            local renderedBall = M.Renderer.GetBall()
            if renderedBall then exclusions[#exclusions + 1] = renderedBall end

            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = exclusions
            params.RespectCanCollide = true

            local side = Vector3.new(-plan.direction.Z, 0, plan.direction.X)
            local shoulder = side * math.max(0.5, f.root.Size.X * 0.4)
            local origin = f.context.goal.Position
            local previous = f.root.Position
            local duration = M.Dive.Constants.DurationSeconds
            local time = 0

            while time < duration - 0.000001 do
                time = math.min(duration, time + 0.05)
                local position = self:_diveRoot(f, plan, time).Position
                local offset = position - origin
                local depth = offset:Dot(f.context.forward)
                if depth < -0.5 or depth > self._Rush.GoalDepth then return false end
                if math.abs(offset:Dot(f.context.right)) > f.halfWidth + 2 then return false end
                local travel = position - previous
                if travel.Magnitude > 0.001 then
                    for _, shift in ipairs({ Vector3.zero, shoulder, -shoulder }) do
                        if workspace:Raycast(previous + shift, travel, params) then return false end
                    end
                end
                previous = position
            end
            return true
        end

        function DmcGoalkeeperEngine:_rushPlan(f)
            local M = self._M
            local best
            local toward = unitVec(f.targetPosition - f.root.Position, f.context.forward)
            for _, name in ipairs({ "F", "LF", "L", "LB", "RF", "R", "RB", "B" }) do
                local choice = M.Dive.GetDirectionChoiceByName(name)
                local direction = M.Dive.GetWorldDirection(choice, f.cameraCF, unitVec(f.rootCF.LookVector))
                if self:_rushDirectionAllowed(direction, f.context) and direction:Dot(toward) > 0.50 then
                    local plan = {
                        kind = "DIVE",
                        name = name,
                        choice = choice,
                        direction = direction,
                        origin = f.rootCF,
                        delay = 0,
                        assist = nil,
                    }
                    local contact = self:_rushContact(f, plan)
                    if contact then
                        plan.contact = contact
                        plan.score = contact + 0.08 * (1 - direction:Dot(toward))
                        if (not best or plan.score < best.score) and self:_rushPathClear(f, plan) then
                            best = plan
                        end
                    end
                end
            end
            return best
        end

        function DmcGoalkeeperEngine:_tryCloseRush(character, root, humanoid)
            local M = self._M
            local Rush = self._Rush
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            if os.clock() < Rush.nextScan then return false end
            Rush.nextScan = os.clock() + Rush.ScanInterval

            if os.clock() - Rush.lastSeenAt > 0.15 then
                Rush.candidate = nil
            end

            local f = self:_rushSnapshot(character, root, humanoid)
            if not f then
                Rush.candidate = nil
                return false
            end

            Rush.lastSeenAt = os.clock()
            local key = tostring(f.ballId) .. ":" .. tostring(f.owner)
            if Rush.candidate ~= key then
                Rush.candidate = key
                Rush.candidateSince = os.clock()
                return false
            end
            if os.clock() - Rush.candidateSince < Rush.ConfirmSeconds then
                return false
            end

            local plan = self:_rushPlan(f)
            if not plan or os.clock() - f.readClock > 0.05 then
                return false
            end

            local current = self:_readBall()
            if current.phase ~= "OWNED" or current.owner ~= f.owner or current.ballId ~= f.ballId then
                return false
            end
            if not lp or lp.Character ~= character or not self._Config.CloseRangeRush then return false end
            if not self:_authorizedFrame(f) or self:_blocked(character, root) or self:_inputActive() then return false end
            if M.Actors.GetCharacter(M.Actors.GetByUserId(f.owner)) ~= f.target then return false end

            local camera = workspace.CurrentCamera
            local cameraCF = camera and camera.CFrame or root.CFrame
            if unitVec(cameraCF.LookVector):Dot(unitVec(f.cameraCF.LookVector)) < 0.999 then
                return false
            end

            local actualChoice = M.Dive.GetDirectionChoice(plan.direction, cameraCF, unitVec(root.CFrame.LookVector))
            if actualChoice.Name ~= plan.choice.Name then return false end

            if self._S.ownedMove then self:_releaseMove(true) end
            local previousMove = M.Controllers.GetMoveCommand(character)
            if not finiteVector(previousMove) then return false end

            local wrote = false
            local ok, started = pcall(function()
                wrote = true
                M.Controllers.SetMoveCommand(character, plan.direction)
                local selected = M.Dive.GetDirectionChoice(M.Controllers.GetMoveCommand(character), cameraCF, unitVec(root.CFrame.LookVector))
                if selected.Name ~= plan.choice.Name then return false end
                local finalBall = self:_readBall()
                if finalBall.phase ~= "OWNED" or finalBall.owner ~= f.owner or finalBall.ballId ~= f.ballId or not self._Config.CloseRangeRush then
                    return false
                end
                return M.Role.Dive()
            end)

            local restored, restoreError = pcall(function()
                if not wrote or not lp or lp.Character ~= character or not character.Parent then return end
                local move = M.Controllers.GetMoveCommand(character)
                if not finiteVector(move) then error("Cannot read movement after rush") end
                if move.Magnitude > 0.01 and move.Unit:Dot(plan.direction) > 0.999 then
                    M.Controllers.SetMoveCommand(character, previousMove)
                end
            end)

            Rush.candidate = nil
            if not restored then
                self._store:Set("Goalkeeper.AutoDive", false)
                self:_report("CLOSE RUSH MOVEMENT", restoreError)
            end

            if not ok then
                self._store:Set("Goalkeeper.CloseRangeRush", false)
                pcall(M.Role.Cleanup)
                self:_report("CLOSE RUSH", started)
                self:_status("RUSH DISABLED", "Native dive failed; shot saves active")
                return false
            end

            if started ~= true then return false end

            self._S.nextActionAt = math.max(self._S.nextActionAt, os.clock() + M.Dive.Constants.RepeatDelaySeconds)
            self._S.nextPlanAt = 0
            self._S.allowPositioning = false
            self._S.pending = { kind = "RUSH", at = os.clock(), ballId = f.ballId }
            self:_recordRequest("DIVE", nil)
            self._Stats.RushRequests = self._Stats.RushRequests + 1
            self:_status("CLOSE-RANGE RUSH", string.format("%s rush intercept (%.3fs)", plan.name, plan.contact))
            return true
        end

        --====================================================================
        -- PRE-SHOT ANGLE COVERAGE
        --====================================================================
        function DmcGoalkeeperEngine:_coverageTarget(context, ballPosition, ballVelocity)
            local lead = flatVec(ballVelocity) * self._Config.CoverageLeadSeconds
            if lead.Magnitude > self._Config.CoverageMaximumLead then
                lead = lead.Unit * self._Config.CoverageMaximumLead
            end
            local offset = ballPosition + lead - context.goal.Position
            local x = offset:Dot(context.right)
            local z = offset:Dot(context.forward)
            local width = self:_goalHalfWidth(context)

            if z <= 2 or z > self._Config.CoverageRange or math.abs(x) > width + 22 then
                return nil
            end

            local depth = math.min(
                math.clamp(z * 0.30, self._Config.CoverageMinimumDepth, math.max(self._Config.CoverageMinimumDepth, self._Config.HomeDepth)),
                z - 1.25
            )
            local left = Vector3.new(-width - x, 0, -z)
            local right = Vector3.new(width - x, 0, -z)
            local bisector = left.Unit + right.Unit
            if math.abs(bisector.Z) < 0.0001 then return nil end

            local lateral = x + (depth - z) * bisector.X / bisector.Z
            local limit = math.max(0.5, width - 1.5)
            lateral = math.clamp(lateral, -limit, limit)

            return context.goal.Position + context.forward * depth + context.right * lateral
        end

        function DmcGoalkeeperEngine:_coverageSnapshot(character, root, humanoid, ball, context)
            local M = self._M
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            if ball.phase ~= "OWNED" or not finite(ball.owner) or (lp and ball.owner == lp.UserId) then
                return nil
            end

            local actor = M.Actors.GetByUserId(ball.owner)
            local target = actor and M.Actors.GetCharacter(actor)
            local targetHumanoid = target and target:FindFirstChildOfClass("Humanoid")
            if not targetHumanoid or targetHumanoid.Health <= 0 then return nil end

            local ownTeam = lp and M.Teams.GetActorTeamName(lp)
            local otherTeam = M.Teams.GetActorTeamName(actor)
            if ownTeam == nil or otherTeam == nil or ownTeam == otherTeam then return nil end
            if M.Match.IsGoalkeeperCharacter(target) then return nil end

            local ballPosition = M.Renderer.GetPosition()
            local actorPosition = M.Motion.GetPosition(target)
            local velocity = M.Motion.GetVelocity(target)
            if not finiteVector(ballPosition) or not finiteVector(actorPosition) or not finiteVector(velocity) then
                return nil
            end
            if (ballPosition - actorPosition).Magnitude > 7 then return nil end

            local rootOffset = root.Position - context.goal.Position
            local depth = rootOffset:Dot(context.forward)
            if depth < -1 or depth > self._Rush.GoalDepth or math.abs(rootOffset:Dot(context.right)) > self:_goalHalfWidth(context) + 2 then
                return nil
            end

            local destination = self:_coverageTarget(context, ballPosition, velocity)
            if not destination then return nil end

            return {
                isCoverage = true,
                character = character,
                root = root,
                humanoid = humanoid,
                context = context,
                target = target,
                targetHumanoid = targetHumanoid,
                owner = ball.owner,
                ballId = ball.ballId,
                coverageTarget = destination,
                state = { Position = ballPosition },
                flightKey = "OWNER:" .. tostring(ball.owner),
                readClock = os.clock(),
                goalFrame = context.goal.CFrame,
            }
        end

        function DmcGoalkeeperEngine:_coverCarrier(character, root, humanoid, ball, context, dt)
            local M = self._M
            if not self._Config.PreShotCoverage or not self._Config.PositionAssist
                or self._S.jump or self._S.controller or not M.Controllers.IsLanded(character, humanoid) then
                self._S.coverageFrame = nil
                self._S.allowPositioning = false
                self:_releaseMove(true)
                return false
            end

            if self._Config.RespectManualMovement and self:_inputActive() then
                self._S.manualUntil = os.clock() + self._Config.ManualReleaseGrace
                self._S.coverageFrame = nil
                self._S.allowPositioning = false
                self:_releaseMove(false)
                return false
            end

            local frame = self._S.coverageFrame
            local clock = os.clock()
            if not frame or clock >= self._S.coverageNextAt or frame.owner ~= ball.owner
                or frame.root ~= root or frame.context.goal ~= context.goal or frame.goalFrame ~= context.goal.CFrame then
                frame = self:_coverageSnapshot(character, root, humanoid, ball, context)
                self._S.coverageFrame = frame
                self._S.coverageNextAt = clock + 1 / self._Config.CoverageUpdateHz
            end

            if not frame or clock - frame.readClock > self._Config.CachedFrameMaxAge
                or not frame.target.Parent or frame.targetHumanoid.Health <= 0 then
                self._S.allowPositioning = false
                self:_releaseMove(true)
                return false
            end

            local current = self:_readBall()
            if current.phase ~= "OWNED" or current.owner ~= frame.owner or current.ballId ~= frame.ballId then
                self:_invalidateFrame(true)
                return false
            end

            self._S.allowPositioning = true
            self:_position(frame, dt)
            if self._S.allowPositioning then
                self:_status("COVERING ANGLE", self._S.positionActive and "Adjusting before shot" or "Holding covered angle")
            end
            return true
        end

        --====================================================================
        -- MANUAL SMART DIVE (For Keybind E & HUD Button)
        --====================================================================
        function DmcGoalkeeperEngine:TriggerManualSmartDive()
            local M = self:_resolveModules()
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local character = lp and lp.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not (M and character and humanoid and root and humanoid.Health > 0) then
                return false
            end
            if not M.Match.IsGoalkeeperCharacter(character) then
                return false
            end

            local f = self:_snapshot(character, root, humanoid)
            if f and f.eta and f.eta > 0 and f.eta <= self._Config.PredictionHorizon then
                local plan = self:_planSave(f)
                if plan and plan.kind == "JUMP" then
                    if pcall(M.Movement.Jump) then
                        self:_status("SMART DIVE: JUMP", "High ball intercept")
                        return true
                    end
                elseif plan and (plan.kind == "DIVE" or plan.kind == "JUMP_DIVE") then
                    local zeroPlan = table.clone(plan)
                    zeroPlan.kind = "DIVE"
                    zeroPlan.delay = 0
                    if self:_requestDive(f, zeroPlan, true) then
                        return true
                    end
                end
            end

            local ok, res = pcall(M.Role.Dive)
            return ok and res == true
        end

        --====================================================================
        -- MAIN HEARTBEAT TICK
        --====================================================================
        function DmcGoalkeeperEngine:_tick(dt)
            local S = self._S
            if not S.alive then return end

            local M = self:_resolveModules()
            if not M then
                self:_status("WAITING MODULES", "Loading game modules...")
                return
            end
            self:_bindRemotes()
            self:_serviceOwnedMotion()

            if not self._Config.Enabled then
                if self:_hasOwnedState() then
                    self:ReleaseOwnedState(true)
                end
                self:_status("OFF", S.runtimeError and "Runtime error paused" or "Manual controls untouched")
                return
            end

            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            self._localPlayer = lp
            local character = lp and lp.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")

            if not root or not humanoid or humanoid.Health <= 0 then
                if self:_hasOwnedState() then
                    self:ReleaseOwnedState(false)
                end
                self:_status("NO CHARACTER")
                return
            end

            if character ~= S.lastChar then
                if self:_hasOwnedState() then
                    self:ReleaseOwnedState(false)
                else
                    self:_invalidateFrame(false)
                end
                S.jump = nil
                S.pending = nil
                S.lastChar = character
                S.ballSignature = nil
                S.currentContext = nil
                S.missingSince = nil
            end

            if not M.Match.IsGoalkeeperCharacter(character) then
                if self:_hasOwnedState() then
                    self:ReleaseOwnedState(true)
                end
                self:_status("WAITING FOR GK", "Manual controls untouched")
                return
            end

            S.wasKeeper = true
            local jumpWasQueued = self:_updateJump(character, root, humanoid)
            if self:_queuedJumpMustCancel(nil) then
                self:_cancelOwnedJumpQueue()
            end

            if not S.focused then
                self:_invalidateFrame(true)
                self:_cancelOwnedJumpQueue()
                self:_status("WINDOW UNFOCUSED")
                return
            end

            if self:_isUiBusy() or os.clock() < S.manualActionUntil then
                self:_invalidateFrame(false)
                self:_status(self:_isUiBusy() and "INTERFACE OPEN" or "MANUAL ACTION", "Automatic requests paused")
                return
            end

            local ball = self:_readBall()
            S.ballPhase = ball.phase
            local signature = tostring(ball.ballId) .. ":" .. ball.phase .. ":" .. tostring(ball.flightKey or ball.owner)
            if signature ~= S.ballSignature then
                self:_invalidateFrame(true)
                S.ballSignature = signature
                S.observedBallId = ball.ballId
            end

            local context = self:_contextFor(root, ball.state)
            if not context then
                self:_invalidateFrame(true)
                self:_cancelOwnedJumpQueue()
                S.currentContext = nil
                self:_status("WAITING FOR TEAM / GOAL")
                return
            end

            if S.currentContext and (S.currentContext.goal ~= context.goal or S.currentContext.team ~= context.team) then
                self:_invalidateFrame(true)
                self:_cancelOwnedJumpQueue()
            end
            S.currentContext = context

            if self:_queuedJumpMustCancel(ball) then
                self:_cancelOwnedJumpQueue()
            end

            if jumpWasQueued and S.jump then
                S.allowPositioning = false
                if S.jump and S.jump.phase == "QUEUED" then
                    self:_status("JUMP QUEUED", "Waiting for takeoff")
                end
                return
            end

            if S.controller then
                S.allowPositioning = false
                self:_releaseMove(false)
                return
            end

            local why = self:_blocked(character, root)
            if why then
                self:_invalidateFrame(false)
                self:_status(why)
                return
            end

            if UserInputService:GetFocusedTextBox() then
                self:_invalidateFrame(true)
                self:_status("TEXT INPUT")
                return
            end

            if ball.phase ~= "MOVEMENT" then
                S.lastFrame = nil
                S.lastAdvice = nil

                if ball.phase == "OWNED" then
                    S.ballInfo = (lp and ball.owner == lp.UserId) and "Held by you" or "Held by another actor"
                    S.missingSince = nil

                    local rushOK, rushed = pcall(self._tryCloseRush, self, character, root, humanoid)
                    if not rushOK then
                        self._store:Set("Goalkeeper.CloseRangeRush", false)
                        self._Rush.candidate = nil
                        self:_report("CLOSE RUSH DISABLED", rushed)
                    elseif rushed then
                        S.coverageFrame = nil
                        return
                    end

                    local coverageOK, covered = pcall(self._coverCarrier, self, character, root, humanoid, ball, context, dt)
                    if not coverageOK then
                        self._store:Set("Goalkeeper.PreShotCoverage", false)
                        self:_invalidateFrame(true)
                        self:_report("PRE-SHOT COVERAGE DISABLED", covered)
                    elseif covered then
                        return
                    end
                else
                    self._Rush.candidate = nil
                    self:_invalidateFrame(true)
                end

                S.allowPositioning = false
                self:_releaseMove(true)
                self:_unavailableStatus(ball, context)
                return
            end

            self._Rush.candidate = nil
            S.missingSince = nil
            S.ballInfo = "Movement trajectory available"

            if S.lastFrame and (S.lastFrame.flightKey ~= ball.flightKey or S.lastFrame.world ~= ball.world or S.lastFrame.root ~= root) then
                self:_invalidateFrame(true)
            end
            if S.lastFrame and self:_trajectoryChanged(S.lastFrame, ball) then
                S.nextPlanAt = 0
            end

            if os.clock() < S.nextPlanAt then
                if S.allowPositioning and S.lastFrame then
                    self:_position(S.lastFrame, dt)
                end
                return
            end

            local f, reason, unavailable = self:_snapshot(character, root, humanoid)
            S.lastFrame = f
            if not f then
                self:_invalidateFrame(true)
                if unavailable then
                    self:_unavailableStatus(unavailable, context)
                else
                    self:_status(reason or "NO STATE")
                end
                return
            end

            S.currentContext = f.context
            f.plannerAnchor = os.clock()
            S.nextPlanAt = self:_plannerDeadline(f)

            if not f.eta or f.eta <= 0 then
                S.lastAdvice = nil
                S.allowPositioning = self._Config.PositionMode ~= "THREATS"
                self:_position(f, dt)
                self:_status(
                    "READY / " .. f.context.mode,
                    S.allowPositioning and "Home positioning active" or "Idle movement off"
                )
                return
            end

            if f.eta > self._Config.PredictionHorizon then
                S.lastAdvice = nil
                S.allowPositioning = true
                self:_position(f, dt)
                self:_status("TRACKING", string.format("Goal in %.2fs", f.eta))
                return
            end

            S.allowPositioning = false
            local plan, noPlan = self:_planSave(f)
            self:_trackPlanWindow(f, plan)
            S.nextPlanAt = self:_plannerDeadline(f)

            if plan and (plan.kind == "DIVE" or plan.kind == "JUMP_DIVE" or plan.kind == "JUMP") then
                S.lastAdvice = {
                    DirectionName = plan.name or plan.kind,
                    WorldDirection = plan.direction,
                    OffsetSeconds = plan.contact and plan.contact.time or f.eta,
                    AssistActive = plan.useAssist == true,
                    IsLegalHeight = true,
                    MissDistance = plan.contact and plan.contact.miss or 0,
                    NeedsJump = plan.kind == "JUMP" or plan.kind == "JUMP_DIVE",
                }
            else
                S.lastAdvice = nil
            end

            if plan and plan.kind == "HOLD" then
                self:_confirmHold(f)
                return
            end

            if not plan then
                S.allowPositioning = true
                self:_position(f, dt)
                self:_status(noPlan or "NO VERIFIED CONTACT", "No blind dive")
                return
            end

            if os.clock() < S.nextActionAt then
                S.allowPositioning = true
                self:_position(f, dt)
                self:_status("ACTION COOLDOWN")
                return
            end

            if plan.kind == "JUMP" or plan.kind == "JUMP_DIVE" then
                self:_requestJump(f, plan)
            elseif plan.delay > 0 then
                S.nextPlanAt = math.min(S.nextPlanAt, f.readClock + plan.delay)
                S.allowPositioning = true
                self:_position(f, dt)
                self:_status("TIMING DIVE " .. tostring(plan.name), string.format("Replan in %.2fs", math.max(0, S.nextPlanAt - os.clock())))
            else
                self:_requestDive(f, plan, false)
            end
        end

        function DmcGoalkeeperEngine:Step(dt)
            local S = self._S
            if not S.alive or S.loopBusy or os.clock() < S.runtimeRetryAt then
                return
            end
            S.loopBusy = true
            local ok, err = xpcall(function()
                self:_tick(dt)
            end, debug.traceback)
            S.loopBusy = false

            if not ok then
                S.runtimeFailures = S.runtimeFailures + 1
                S.runtimeError = tostring(err)
                S.runtimeRetryAt = os.clock() + self._Config.RuntimeErrorRetrySeconds
                pcall(self.ReleaseOwnedState, self, true)
                if S.runtimeFailures >= self._Config.RuntimeErrorLimit then
                    self._store:Set("Goalkeeper.AutoDive", false)
                end
                self:_status(self._Config.Enabled and "RUNTIME ERROR" or "OFF", S.runtimeError:match("[^\n]+"))
                self:_report("RUNTIME", err)
            elseif self._Config.Enabled then
                S.runtimeFailures = 0
                S.runtimeRetryAt = 0
                S.runtimeError = nil
            end
            self:_flushStatusDisplay()
        end

        function DmcGoalkeeperEngine:GetDisplayStatus()
            self:_flushStatusDisplay()
            return self._S.displayName, self._S.displayDetail
        end

        function DmcGoalkeeperEngine:GetTelemetryInfo()
            local f = self._S.lastFrame
            return {
                GoalPosition = f and f.goalPosition or nil,
                ETA = f and f.eta or nil,
                DiveAdvice = self._S.lastAdvice,
                DisplayStatus = self._S.displayName,
                DisplayDetail = self._S.displayDetail,
                PlannerMs = self._S.plannerMilliseconds,
                Stats = self._Stats,
            }
        end

        function DmcGoalkeeperEngine:Destroy()
            if not self._S.alive then
                return
            end
            self._S.alive = false
            pcall(self.ReleaseOwnedState, self, true)
            self._janitor:Destroy()
        end

        return DmcGoalkeeperEngine
    end)

    --========================================================================
    -- BOOTSTRAP PART 2
    --========================================================================
    local ctx = LouisHub.Context
    local PhysicsPredictorClass = LouisHub.Require("Engine/PhysicsPredictor")
    local GoalTargetSolverClass = LouisHub.Require("Engine/GoalTargetSolver")
    local VolleyAnalyzerClass = LouisHub.Require("Engine/VolleyAnalyzer")
    local PassLaneAnalyzerClass = LouisHub.Require("Engine/PassLaneAnalyzer")
    local TackleAnalyzerClass = LouisHub.Require("Engine/TackleAnalyzer")
    local GoalkeeperAnalyzerClass = LouisHub.Require("Engine/GoalkeeperAnalyzer")
    local DmcGoalkeeperEngineClass = LouisHub.Require("Engine/DmcGoalkeeperEngine")

    local physicsPredictor = PhysicsPredictorClass.new(ctx.Ball, ctx.Match)
    local goalTargetSolver = GoalTargetSolverClass.new(ctx.Match, ctx.Ball, ctx.Player, physicsPredictor)
    local volleyAnalyzer = VolleyAnalyzerClass.new(ctx.Ball, ctx.Player, ctx.Match)
    local passLaneAnalyzer = PassLaneAnalyzerClass.new(ctx.Player, ctx.Match, goalTargetSolver)
    local tackleAnalyzer = TackleAnalyzerClass.new(ctx.Player, ctx.Ball, ctx.Match)
    local goalkeeperAnalyzer = GoalkeeperAnalyzerClass.new(ctx.Match, ctx.Ball, ctx.Player, physicsPredictor)
    local dmcGoalkeeper = DmcGoalkeeperEngineClass.new(ctx.Store, ctx.Player, ctx.Match)

    goalkeeperAnalyzer:Start()

    ctx.Engines = {
        Physics = physicsPredictor,
        GoalSolver = goalTargetSolver,
        Volley = volleyAnalyzer,
        PassLane = passLaneAnalyzer,
        Tackle = tackleAnalyzer,
        Goalkeeper = goalkeeperAnalyzer,
        DmcGK = dmcGoalkeeper,
    }

    LouisHub.OnDestroy(function()
        pcall(function() dmcGoalkeeper:Destroy() end)
        pcall(function() goalkeeperAnalyzer:Destroy() end)
    end)

    LouisHub.PartLoaded[2] = true
    print(string.format("[LouisHub v%s] Part 2/4 initialized (Striker Solvers + Full Dmc Goalkeeper Engine ready)", LouisHub.Version))
end

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.2.0
-- PART 3/4: AUTOMATION CONTROLLERS, DMC AUTO-DRIBBLE & 2D/3D VISUALS
-- Requires Part 1/4 & Part 2/4 loaded in getgenv().LouisHub
--============================================================================
do
    local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
    local LouisHub = GlobalEnv.LouisHub

    if type(LouisHub) ~= "table"
        or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1] and LouisHub.PartLoaded[2])
    then
        error("[LouisHub] Part 1/4 and Part 2/4 must be executed before Part 3/4!", 2)
    end

    local Players = LouisHub.SafeService("Players")
    local RunService = LouisHub.SafeService("RunService")
    local UserInputService = LouisHub.SafeService("UserInputService")
    local GuiService = LouisHub.SafeService("GuiService")
    local CoreGuiDirect = LouisHub.SafeService("CoreGui", true)
    local CoreGuiCloned = LouisHub.SafeService("CoreGui")

    local function flatVec(v)
        return Vector3.new(v.X, 0, v.Z)
    end

    local function flatUnit(v, fallback)
        if typeof(v) ~= "Vector3" then
            return fallback
        end
        local fv = Vector3.new(v.X, 0, v.Z)
        if fv.Magnitude > 1e-4 then
            return fv.Unit
        end
        return fallback
    end

    local function finite(n)
        return type(n) == "number" and n == n and math.abs(n) < math.huge
    end

    local function finiteVector(v)
        return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
    end

    local function createExecutorGui(name)
        local gui = Instance.new("ScreenGui")
        gui.Name = name
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.DisplayOrder = 999999

        local parented = false

        local function tryParent(target)
            if not target or typeof(target) ~= "Instance" then
                return false
            end
            local ok = pcall(function()
                gui.Parent = target
            end)
            return ok and gui.Parent ~= nil
        end

        if type(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and tryParent(hui) then
                parented = true
            end
        end

        if not parented and tryParent(CoreGuiDirect) then
            parented = true
        end

        if not parented and tryParent(CoreGuiCloned) then
            parented = true
        end

        if not parented and Players then
            local lp = Players.LocalPlayer
            if lp then
                local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
                if tryParent(pg) then
                    parented = true
                end
            end
        end

        if not parented then
            warn("[LouisHub] Failed to parent ScreenGui to gethui/CoreGui/PlayerGui!")
        end

        return gui
    end

    --========================================================================
    -- MODULE: Automation/ActionDispatcher (Scoped Wrap + True Monkey Patch)
    --========================================================================
    LouisHub.Define("Automation/ActionDispatcher", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local ActionDispatcher = {}
        ActionDispatcher.__index = ActionDispatcher

        function ActionDispatcher.new(store, hookGuard, playerBridge, ballBridge, matchBridge, engines)
            local self = setmetatable({
                _store = store,
                _hookGuard = hookGuard,
                _player = playerBridge,
                _ball = ballBridge,
                _match = matchBridge,
                _engines = engines,
                _isShootingSequence = false,
                _lastActionAt = {},

                _activeShotAimRay = nil,
                _activeShotCurve = nil,
                _suppressShotAimAssist = false,
                _activeDodgeDir = nil,
                _activeDodgeUntil = 0,
                _activeGkDiveWorldDir = nil,
                _shotCamLockConn = nil,
                _hooksInstalled = false,
                _monkeyPatchConn = nil,
            }, ActionDispatcher)

            self:InstallScopedHooks()

            if self._store:Get("Meta.MonkeyPatchMode") == true then
                self:ApplyMonkeyPatches()
            end

            self._monkeyPatchConn = self._store:OnChanged("Meta.MonkeyPatchMode", function(enabled)
                if enabled == true then
                    self:ApplyMonkeyPatches()
                else
                    self:RemoveMonkeyPatches()
                end
            end)

            return self
        end

        function ActionDispatcher:InstallScopedHooks()
            if self._hooksInstalled or not self._hookGuard then
                return
            end
            self._hooksInstalled = true

            local reticleMod = GameModules.Get(GameModules.Paths.ClientReticle)
            if reticleMod then
                self._hookGuard:WrapTagged("Scoped", reticleMod, "GetCameraAimRayWithoutHit", function(origFn, guard)
                    return function(...)
                        if self._activeShotAimRay and guard:IsBypassEnabled() then
                            local src = self._activeShotAimRay
                            return {
                                Origin = src.Origin,
                                Direction = src.Direction,
                                CameraCFrame = src.CameraCFrame,
                                CameraFieldOfView = src.CameraFieldOfView,
                                CameraViewportSize = src.CameraViewportSize,
                                ScreenPosition = src.ScreenPosition,
                                IsAirborne = src.IsAirborne,
                            }
                        end
                        return origFn(...)
                    end
                end)
            end

            local shotAssistMod = GameModules.Get(GameModules.Paths.ShotAimAssist)
            if shotAssistMod then
                self._hookGuard:WrapTagged("Scoped", shotAssistMod, "GetAssistedDirection", function(origFn, guard)
                    return function(...)
                        if self._suppressShotAimAssist and guard:IsBypassEnabled() then
                            return nil
                        end
                        return origFn(...)
                    end
                end)
            end

            local cpvMod = GameModules.Get(GameModules.Paths.ChargePathVelocity)
            if cpvMod then
                self._hookGuard:WrapTagged("Scoped", cpvMod, "GetLaunchVelocity", function(origFn, guard)
                    return function(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10, p11, p12)
                        if self._activeShotCurve ~= nil and self._isShootingSequence and guard:IsBypassEnabled() then
                            p12 = self._activeShotCurve
                        end
                        return origFn(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10, p11, p12)
                    end
                end)
                self._hookGuard:WrapTagged("Scoped", cpvMod, "Get", function(origFn, guard)
                    return function(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10)
                        if self._activeShotCurve ~= nil and self._isShootingSequence and guard:IsBypassEnabled() then
                            p10 = self._activeShotCurve
                        end
                        return origFn(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10)
                    end
                end)
            end

            local shootSharedMod = GameModules.Get(GameModules.Paths.Shoot)
            if shootSharedMod then
                self._hookGuard:WrapTagged("Scoped", shootSharedMod, "GetSpin", function(origFn, guard)
                    return function(char, vel, repVel, curve, chargeSec)
                        if self._activeShotCurve ~= nil and self._isShootingSequence and guard:IsBypassEnabled() then
                            if char == nil or char == self._player:GetCharacter() then
                                curve = self._activeShotCurve
                            end
                        end
                        return origFn(char, vel, repVel, curve, chargeSec)
                    end
                end)
            end

            local protoMod = GameModules.Get(GameModules.Paths.ActionRemoteProtocol)
            if protoMod then
                for _, methodName in ipairs({ "Start", "Update", "Release" }) do
                    self._hookGuard:WrapTagged("Scoped", protoMod, methodName, function(origFn, guard)
                        return function(cmd)
                            if self._activeShotCurve ~= nil and self._isShootingSequence and guard:IsBypassEnabled() and type(cmd) == "table" then
                                local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
                                local kickKind = cmds and cmds.Kinds and cmds.Kinds.Kick or "Kick"
                                if cmd.Kind == kickKind or (cmds and cmds.IsVolley and cmds.IsVolley(cmd)) then
                                    if self._activeShotCurve ~= 0 then
                                        cmd.Curve = self._activeShotCurve
                                    end
                                end
                            end
                            return origFn(cmd)
                        end
                    end)
                end
            end

            local dodgeMod = GameModules.Get(GameModules.Paths.Dodge)
            if dodgeMod then
                self._hookGuard:WrapTagged("Scoped", dodgeMod, "GetDashDirection", function(origFn, guard)
                    return function(char, fallback)
                        if self._activeDodgeDir and os.clock() <= self._activeDodgeUntil and guard:IsBypassEnabled() then
                            local lpChar = self._player:GetCharacter()
                            if char == nil or char == lpChar then
                                return self._activeDodgeDir
                            end
                        end
                        return origFn(char, fallback)
                    end
                end)
            end

            local gkDiveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
            local actionMotion = GameModules.Get(GameModules.Paths.ActionMotion)
            if gkDiveMod then
                self._hookGuard:WrapTagged("Scoped", gkDiveMod, "GetDirectionChoice", function(origFn, guard)
                    return function(moveCmd, basisCF, fallbackLook)
                        if self._activeGkDiveWorldDir and guard:IsBypassEnabled() then
                            local desired = flatUnit(self._activeGkDiveWorldDir, nil)
                            if desired and basisCF then
                                local choices = (actionMotion and actionMotion.DirectionChoices) or {}
                                local bestChoice = nil
                                local bestDot = -math.huge
                                for _, choice in pairs(choices) do
                                    local wDir = gkDiveMod.GetWorldDirection(choice, basisCF, fallbackLook)
                                    local d = wDir:Dot(desired)
                                    if d > bestDot then
                                        bestDot = d
                                        bestChoice = choice
                                    end
                                end
                                if bestChoice then
                                    return bestChoice
                                end
                            end
                        end
                        return origFn(moveCmd, basisCF, fallbackLook)
                    end
                end)
            end
        end

        function ActionDispatcher:ApplyMonkeyPatches()
            if not self._hookGuard then
                return
            end

            local shotAssistMod = GameModules.Get(GameModules.Paths.ShotAimAssist)
            if shotAssistMod then
                self._hookGuard:WrapTagged("MonkeyPatch", shotAssistMod, "GetAssistedDirection", function(origFn, guard)
                    return function(aimRay, startPos, launchVel, spin, boundaryWorld, goalParts, strengthScale, userId)
                        if guard:IsMonkeyPatchEnabled() and not self._isShootingSequence then
                            local lp = self._player:GetLocalPlayer()
                            if lp and userId == lp.UserId and not self._match:IsGoalkeeper() then
                                local sol = self._engines and self._engines.GoalSolver and self._engines.GoalSolver:GetLastSolution()
                                if sol and sol.TargetPosition and sol.Zone and sol.Zone.InRange and not sol.Blocked then
                                    local aimDir = (type(aimRay) == "table" and aimRay.Direction) or flatUnit(launchVel, Vector3.new(0, 0, -1))
                                    local desiredDir = (sol.TargetPosition - startPos)
                                    if desiredDir.Magnitude > 1e-4 and aimDir and aimDir.Magnitude > 1e-4 then
                                        local a = aimDir.Unit
                                        local b = desiredDir.Unit
                                        local cross = a:Cross(b)
                                        if cross.Magnitude > 1e-4 then
                                            local angle = math.acos(math.clamp(a:Dot(b), -1, 1))
                                            local maxBend = math.rad(14)
                                            local rot = CFrame.fromAxisAngle(cross.Unit, math.min(angle, maxBend))
                                            return rot * a, rot
                                        end
                                    end
                                end
                            end
                        end
                        return origFn(aimRay, startPos, launchVel, spin, boundaryWorld, goalParts, strengthScale, userId)
                    end
                end)
            end

            local cpvMod = GameModules.Get(GameModules.Paths.ChargePathVelocity)
            if cpvMod then
                self._hookGuard:WrapTagged("MonkeyPatch", cpvMod, "GetLaunchVelocity", function(origFn, guard)
                    return function(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10, p11, p12)
                        if guard:IsMonkeyPatchEnabled() and not self._isShootingSequence then
                            if p1 == self._player:GetCharacter() and (p12 == nil or p12 == 0) and self._store:Get("Striker.AutoCurveBypass") then
                                local sol = self._engines and self._engines.GoalSolver and self._engines.GoalSolver:GetLastSolution()
                                if sol and sol.Curve and sol.Curve ~= 0 and sol.Zone and sol.Zone.InRange then
                                    p12 = sol.Curve
                                end
                            end
                        end
                        return origFn(p1, p2, p3, p4, p5, p6, p7, p8, p9, p10, p11, p12)
                    end
                end)
            end

            local shootSharedMod = GameModules.Get(GameModules.Paths.Shoot)
            if shootSharedMod then
                self._hookGuard:WrapTagged("MonkeyPatch", shootSharedMod, "GetSpin", function(origFn, guard)
                    return function(char, vel, repVel, curve, chargeSec)
                        if guard:IsMonkeyPatchEnabled() and not self._isShootingSequence then
                            if (char == nil or char == self._player:GetCharacter()) and (curve == nil or curve == 0) and self._store:Get("Striker.AutoCurveBypass") then
                                local sol = self._engines and self._engines.GoalSolver and self._engines.GoalSolver:GetLastSolution()
                                if sol and sol.Curve and sol.Curve ~= 0 and sol.Zone and sol.Zone.InRange then
                                    curve = sol.Curve
                                end
                            end
                        end
                        return origFn(char, vel, repVel, curve, chargeSec)
                    end
                end)
            end

            local protoMod = GameModules.Get(GameModules.Paths.ActionRemoteProtocol)
            if protoMod then
                for _, methodName in ipairs({ "Start", "Update", "Release" }) do
                    self._hookGuard:WrapTagged("MonkeyPatch", protoMod, methodName, function(origFn, guard)
                        return function(cmd)
                            if guard:IsMonkeyPatchEnabled() and not self._isShootingSequence and type(cmd) == "table" then
                                local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
                                local kickKind = cmds and cmds.Kinds and cmds.Kinds.Kick or "Kick"
                                if (cmd.Kind == kickKind or (cmds and cmds.IsVolley and cmds.IsVolley(cmd))) and (cmd.Curve == nil or cmd.Curve == 0) then
                                    if self._store:Get("Striker.AutoCurveBypass") then
                                        local sol = self._engines and self._engines.GoalSolver and self._engines.GoalSolver:GetLastSolution()
                                        if sol and sol.Curve and sol.Curve ~= 0 and sol.Zone and sol.Zone.InRange then
                                            cmd.Curve = sol.Curve
                                        end
                                    end
                                end
                            end
                            return origFn(cmd)
                        end
                    end)
                end
            end

            local gkDiveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
            local actionMotion = GameModules.Get(GameModules.Paths.ActionMotion)
            if gkDiveMod then
                self._hookGuard:WrapTagged("MonkeyPatch", gkDiveMod, "GetDirectionChoice", function(origFn, guard)
                    return function(moveCmd, basisCF, fallbackLook)
                        if guard:IsMonkeyPatchEnabled() and not self._activeGkDiveWorldDir then
                            local info = self._engines and self._engines.DmcGK and self._engines.DmcGK:GetTelemetryInfo()
                            local advice = info and info.DiveAdvice
                            if advice and advice.WorldDirection and basisCF then
                                local desired = flatUnit(advice.WorldDirection, nil)
                                if desired then
                                    local choices = (actionMotion and actionMotion.DirectionChoices) or {}
                                    local bestChoice = nil
                                    local bestDot = -math.huge
                                    for _, choice in pairs(choices) do
                                        local wDir = gkDiveMod.GetWorldDirection(choice, basisCF, fallbackLook)
                                        local d = wDir:Dot(desired)
                                        if d > bestDot then
                                            bestDot = d
                                            bestChoice = choice
                                        end
                                    end
                                    if bestChoice then
                                        return bestChoice
                                    end
                                end
                            end
                        end
                        return origFn(moveCmd, basisCF, fallbackLook)
                    end
                end)
            end
        end

        function ActionDispatcher:RemoveMonkeyPatches()
            if self._hookGuard then
                self._hookGuard:RestoreTag("MonkeyPatch")
            end
        end

        function ActionDispatcher:CanAttempt(actionKey, minInterval)
            local now = os.clock()
            local last = self._lastActionAt[actionKey] or 0
            if now - last < (minInterval or 0.12) then
                return false
            end
            self._lastActionAt[actionKey] = now
            return true
        end

        function ActionDispatcher:CreateActionInput(actionName)
            local controls = GameModules.Get(GameModules.Paths.Controls)
            if controls and type(controls.CreateInput) == "function" then
                local ok, inp = pcall(controls.CreateInput, actionName)
                if ok and inp then
                    return inp
                end
            end
            return {
                KeyCode = Enum.KeyCode.Unknown,
                UserInputType = Enum.UserInputType.MouseButton1,
                UserInputState = Enum.UserInputState.Begin,
            }
        end

        function ActionDispatcher:AimCameraAtPoint(worldPoint)
            local cam = workspace.CurrentCamera
            if not (cam and typeof(worldPoint) == "Vector3") then
                return false
            end
            local pos = cam.CFrame.Position
            local delta = worldPoint - pos
            if delta.Magnitude <= 1e-4 then
                return false
            end
            cam.CFrame = CFrame.lookAt(pos, worldPoint)
            return true
        end

        function ActionDispatcher:TriggerJump()
            if not self:CanAttempt("Jump", 0.18) then
                return false
            end
            local movement = GameModules.Get(GameModules.Paths.ClientMovement)
            if movement and type(movement.Jump) == "function" then
                local ok, res = pcall(movement.Jump)
                if ok and res then
                    task.delay(0.08, function()
                        if type(movement.ReleaseJump) == "function" then
                            pcall(movement.ReleaseJump)
                        end
                    end)
                    return true
                end
            end
            local hum = self._player:GetHumanoid()
            if hum then
                hum.Jump = true
                return true
            end
            return false
        end

        function ActionDispatcher:TriggerHeadbutt()
            if not self:CanAttempt("Headbutt", 0.25) then
                return false
            end
            local clientShoot = GameModules.Get(GameModules.Paths.ClientShoot)
            if clientShoot and type(clientShoot.TryHeadbutt) == "function" then
                local inp = self:CreateActionInput("Jump")
                local ok, res = pcall(clientShoot.TryHeadbutt, inp)
                return ok and res == true
            end
            return false
        end

        function ActionDispatcher:TriggerRainbowFlick()
            if not self:CanAttempt("RainbowFlick", 0.45) then
                return false
            end
            if not self._player:CanUseRainbowFlick() then
                return false
            end

            local controls = GameModules.Get(GameModules.Paths.Controls)
            local vim = LouisHub.SafeService("VirtualInputManager")

            if not UserInputService.TouchEnabled and controls and type(controls.GetActionBindInputs) == "function" and vim then
                local ok, inputs = pcall(function()
                    return { controls.GetActionBindInputs("RainbowFlick") }
                end)
                if ok and type(inputs) == "table" then
                    for _, item in ipairs(inputs) do
                        if typeof(item) == "EnumItem" and item.EnumType == Enum.KeyCode then
                            local pressOk = pcall(function()
                                vim:SendKeyEvent(true, item, false, game)
                                task.delay(0.04, function()
                                    pcall(vim.SendKeyEvent, vim, false, item, false, game)
                                end)
                            end)
                            if pressOk then
                                return true
                            end
                        end
                    end
                end
            end

            local proto = GameModules.Get(GameModules.Paths.ActionRemoteProtocol)
            local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
            local rfMod = GameModules.Get(GameModules.Paths.RainbowFlick)
            local tackleFx = GameModules.Get(GameModules.Paths.ClientTackleEffects)
            local clientDodge = GameModules.Get(GameModules.Paths.ClientDodge)
            local clientAim = GameModules.Get(GameModules.Paths.ClientAim)
            local vo = GameModules.Get(GameModules.Paths.ClientVolleyOpportunity)
            local renderer = self._ball:GetRenderer()
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)

            local lp = self._player:GetLocalPlayer()
            local char = self._player:GetCharacter()
            local root = self._player:GetRoot()
            if not (proto and cmds and rfMod and lp and char and root) then
                return false
            end

            local isOwner = self._ball:IsLocalOwner()
            local isVolley = false
            if not isOwner and vo and type(vo.GetEvaluation) == "function" then
                local okEv, ev = pcall(vo.GetEvaluation, char)
                if okEv and ev ~= nil then
                    isVolley = true
                end
            end
            if not (isOwner or isVolley) then
                return false
            end

            if clientDodge and type(clientDodge.EndDribbleForStrike) == "function" then
                pcall(clientDodge.EndDribbleForStrike)
            end
            if clientAim and type(clientAim.Clear) == "function" then
                pcall(clientAim.Clear)
            end

            local shotTime = self._ball:GetServerTime()
            local detachDelay = (rfMod.Constants and rfMod.Constants.BallDetachSeconds) or 0.25
            local graceDelay = (rfMod.Constants and rfMod.Constants.DetachCommandGraceSeconds) or 0.15
            local fallbackActionId = nil

            if isVolley then
                local claim = vo and type(vo.GetClaim) == "function" and vo.GetClaim(char) or nil
                if vo and type(vo.PredictLock) == "function" then
                    pcall(vo.PredictLock, lp.UserId, shotTime + detachDelay, cmds.VolleyTargetKinds and cmds.VolleyTargetKinds.RainbowFlick)
                end
                local vCmd = cmds.RainbowFlick({
                    Mode = cmds.Modes and cmds.Modes.Volley or "Volley",
                    ShotTime = shotTime,
                })
                vCmd.VolleyOpportunity = claim
                proto.Start(vCmd)
                proto.Release(vCmd)
                fallbackActionId = vCmd.SessionId
            else
                local cCmd = cmds.RainbowFlick({ ShotTime = shotTime })
                fallbackActionId = proto.Send(cCmd)
            end

            if type(rfMod.SetWindingUpUntil) == "function" then
                pcall(rfMod.SetWindingUpUntil, lp, shotTime + detachDelay + graceDelay)
            end
            if tackleFx and type(tackleFx.PlayLocalRainbowFlick) == "function" then
                pcall(tackleFx.PlayLocalRainbowFlick)
            end

            task.delay(detachDelay, function()
                if LouisHub._destroyed then
                    return
                end
                local curChar = self._player:GetCharacter()
                if not curChar or self._player:IsRagdolled() then
                    return
                end
                if not (self._ball:IsLocalOwner() or (vo and type(vo.IsLockedBy) == "function" and vo.IsLockedBy(lp))) then
                    return
                end
                if type(rfMod.GetCharacterLaunch) == "function" then
                    local okL, launch = pcall(rfMod.GetCharacterLaunch, curChar)
                    if okL and launch and launch.Position and launch.Velocity then
                        local detachTime = shotTime + detachDelay
                        local dCmd = cmds.RainbowFlick({
                            Mode = cmds.Modes and cmds.Modes.RainbowFlickDetach or "RainbowFlickDetach",
                            AimDirection = launch.Direction,
                            ShotTime = detachTime,
                        })
                        local actionId = proto.Send(dCmd)
                        if renderer and type(renderer.ApplyPredictedState) == "function" and physics and type(physics.NewState) == "function" then
                            local myTeam = self._match:GetLocalTeamName()
                            local predState = physics.NewState(launch.Position, launch.Velocity, physics.BallRadius or 1, detachTime)
                            predState.ActionId = actionId or dCmd.ActionId
                            predState.FallbackActionId = fallbackActionId
                            predState.BlockedGoalTeamName = myTeam
                            predState.LastKickerTeamName = myTeam
                            predState.LastKickerUserId = lp.UserId
                            predState.LastKickKind = cmds.Kinds and cmds.Kinds.RainbowFlick or "RainbowFlick"
                            predState.FlightStartedAt = detachTime
                            pcall(renderer.ApplyPredictedState, predState, true)
                        end
                    end
                end
            end)

            return true
        end

        function ActionDispatcher:_clearShotOverrides()
            if self._shotCamLockConn and self._shotCamLockConn.Connected then
                self._shotCamLockConn:Disconnect()
            end
            self._shotCamLockConn = nil
            self._activeShotAimRay = nil
            self._activeShotCurve = nil
            self._suppressShotAimAssist = false
            self._isShootingSequence = false
        end

        function ActionDispatcher:ExecuteShot(solution, isVolley)
            if self._isShootingSequence then
                return false
            end
            if not self:CanAttempt("Shoot", 0.22) then
                return false
            end
            if self._player:IsRagdolled() or self._player:HasKickBlock() then
                return false
            end

            local clientShoot = GameModules.Get(GameModules.Paths.ClientShoot)
            if not (clientShoot and type(clientShoot.HandleInputBegan) == "function" and type(clientShoot.HandleInputEnded) == "function") then
                return false
            end

            self._isShootingSequence = true
            local bypassOn = self._hookGuard and self._hookGuard:IsBypassEnabled()
            local kickInput = self:CreateActionInput("Kick")

            if bypassOn and solution and solution.CalibratedAimRay then
                self._activeShotAimRay = solution.CalibratedAimRay
                self._suppressShotAimAssist = true
                self._activeShotCurve = (solution.Curve and solution.Curve ~= 0) and solution.Curve or nil
            elseif solution and solution.TargetPosition then
                local aimPoint = solution.TargetPosition
                if solution.CalibratedAimRay and solution.CalibratedAimRay.Direction and solution.LaunchPosition then
                    aimPoint = solution.LaunchPosition + solution.CalibratedAimRay.Direction * 30
                end
                self:AimCameraAtPoint(aimPoint)
                if self._store:Get("Striker.LockAimDuringShot") ~= false then
                    self._shotCamLockConn = RunService.RenderStepped:Connect(function()
                        if self._isShootingSequence and not LouisHub._destroyed then
                            self:AimCameraAtPoint(aimPoint)
                        end
                    end)
                end
            end

            local okBegin, began = pcall(clientShoot.HandleInputBegan, kickInput, false)
            if not (okBegin and began) then
                self:_clearShotOverrides()
                return false
            end

            local holdTime = math.clamp((solution and solution.ChargeSeconds) or 0.28, 0.05, 0.78)
            if isVolley then
                holdTime = math.min(holdTime, 0.12)
            end

            task.delay(holdTime, function()
                if LouisHub._destroyed then
                    self:_clearShotOverrides()
                    return
                end
                if not bypassOn and solution and solution.TargetPosition then
                    local aimPoint = solution.TargetPosition
                    if solution.CalibratedAimRay and solution.CalibratedAimRay.Direction and solution.LaunchPosition then
                        aimPoint = solution.LaunchPosition + solution.CalibratedAimRay.Direction * 30
                    end
                    self:AimCameraAtPoint(aimPoint)
                end
                pcall(clientShoot.HandleInputEnded, kickInput)
                task.delay(0.14, function()
                    self:_clearShotOverrides()
                end)
            end)

            return true
        end

        function ActionDispatcher:IsShooting()
            return self._isShootingSequence
        end

        function ActionDispatcher:Destroy()
            if self._monkeyPatchConn then
                self._monkeyPatchConn:Disconnect()
                self._monkeyPatchConn = nil
            end
            self:RemoveMonkeyPatches()
            self:_clearShotOverrides()
            self._activeDodgeDir = nil
            self._activeGkDiveWorldDir = nil
        end

        return ActionDispatcher
    end)

    --========================================================================
    -- MODULE: Automation/SprintController (Legal Stamina Guard)
    --========================================================================
    LouisHub.Define("Automation/SprintController", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local SprintController = {}
        SprintController.__index = SprintController

        local GUARD_SOURCE = "LouisHubStaminaGuard"

        function SprintController.new(store, playerBridge, matchBridge)
            return setmetatable({
                _store = store,
                _player = playerBridge,
                _match = matchBridge,
                _isGuarding = false,
            }, SprintController)
        end

        function SprintController:SetBlocked(blocked)
            local clientSprint = GameModules.Get(GameModules.Paths.ClientSprint)
            if clientSprint and type(clientSprint.SetBlocked) == "function" then
                pcall(clientSprint.SetBlocked, GUARD_SOURCE, blocked)
            end
            self._isGuarding = blocked
        end

        function SprintController:Step()
            local enabled = self._store:Get("Striker.StaminaGuard") == true
            if not enabled or self._match:IsGoalkeeper() then
                if self._isGuarding then
                    self:SetBlocked(false)
                end
                return
            end

            local sprintMod = GameModules.Get(GameModules.Paths.Sprint)
            local lowThresh = (sprintMod and sprintMod.Constants and sprintMod.Constants.LowStaminaThreshold) or 0.08
            local stamina = self._player:GetStamina()
            local userFloor = math.clamp((self._store:Get("Striker.StaminaFloorPercent") or 10) / 100, 0.03, 0.45)
            local floorAlpha = math.max(userFloor, lowThresh * 0.6)
            local releaseAlpha = math.min(0.95, floorAlpha + 0.12)

            if not self._isGuarding and stamina <= floorAlpha then
                self:SetBlocked(true)
            elseif self._isGuarding and stamina >= releaseAlpha then
                self:SetBlocked(false)
            end
        end

        function SprintController:IsGuarding()
            return self._isGuarding
        end

        function SprintController:Destroy()
            if self._isGuarding then
                self:SetBlocked(false)
            end
        end

        return SprintController
    end)

    --========================================================================
    -- MODULE: Automation/DmcAutoDribble (100% Ported Dmc createStrikerMisc)
    -- Predicts slide tackles & kick charges with ping/pose alignment,
    -- native ownership hooks, pickup readiness wakes & UI-safe manual grace.
    --========================================================================
    LouisHub.Define("Automation/DmcAutoDribble", function(Require)
        local GameModules = Require("Bridge/GameModules")

        local DmcAutoDribble = {}
        DmcAutoDribble.__index = DmcAutoDribble

        local C = {
            Interval = 1 / 60,
            DiscoverySeconds = 0.15,
            Range = 40,
            Lookahead = 0.22,
            KickLookahead = 0.12,
            RetrySeconds = 0.25,
            Step = 0.025,
            Padding = 1.0,
            ManualGrace = 0.15,
            MaximumDisplayLead = 0.20,
            ChargeStateGrace = 0.10,
            MaximumNetworkLead = 0.12,
            PingSampleSeconds = 0.5,
            PickupReadySeconds = 0.35,
        }

        local function attackDirection(value)
            if typeof(value) == "table" or typeof(value) == "Ray" then
                value = value.Direction
            end
            if not finiteVector(value) then
                return nil
            end
            local direction = flatVec(value)
            return direction.Magnitude > 1e-5 and direction.Unit or nil
        end

        local function segmentBox(a, b, half)
            local low, high = 0, 1
            for _, axis in ipairs({ "X", "Y", "Z" }) do
                local origin = a[axis]
                local delta = b[axis] - origin
                local extent = half[axis]
                if math.abs(delta) < 1e-8 then
                    if math.abs(origin) > extent then
                        return false
                    end
                else
                    local enter, leave = (-extent - origin) / delta, (extent - origin) / delta
                    if enter > leave then
                        enter, leave = leave, enter
                    end
                    low, high = math.max(low, enter), math.min(high, leave)
                    if low > high then
                        return false
                    end
                end
            end
            return true
        end

        function DmcAutoDribble.new(store, hookGuard)
            local lp = Players and Players.LocalPlayer or nil
            local self = setmetatable({
                _store = store,
                _hookGuard = hookGuard,
                _localPlayer = lp,
                _alive = true,
                _enabled = false,
                _status = "OFF",
                _lastError = nil,
                _generation = 0,
                _loading = false,
                _N = nil,
                _focused = true,
                _ignoreInputFn = nil,

                _heartbeat = nil,
                _inputConnection = nil,
                _controlConnection = nil,
                _focusLostConn = nil,
                _focusGainConn = nil,
                _storeConn = nil,
                _pickupWindow = nil,
                _scanning = false,
                _manualHadBall = true,
                _attackConnections = {},
                _characterConnections = {},
                _characterIndex = setmetatable({}, { __mode = "k" }),
                _characterIndexReady = false,
                _attacks = setmetatable({}, { __mode = "k" }),
                _nativeOwner = nil,
                _queuedScan = nil,
                _nextPingSample = 0,
                _networkLead = 0,
                _nextTick = 0,
                _nextDiscovery = 0,
                _manualUntil = 0,
                _retryAt = 0,
                _candidates = {},
                _cachedCharacter = nil,
                _stats = {
                    scans = 0,
                    threats = 0,
                    proximityTriggers = 0,
                    tackleTriggers = 0,
                    kickTriggers = 0,
                    attempts = 0,
                    started = 0,
                    nativeBlocked = 0,
                    observerErrors = 0,
                    errors = 0,
                    maxTickMs = 0,
                    readyTicks = 0,
                    blockedTicks = 0,
                    motionAligned = 0,
                    kickStateWithoutPresentation = 0,
                    earlyAttackSamples = 0,
                    pickupReadinessWakes = 0,
                    pickupInputResets = 0,
                },
            }, DmcAutoDribble)

            self._focusLostConn = UserInputService.WindowFocusReleased:Connect(function()
                self._focused = false
            end)
            self._focusGainConn = UserInputService.WindowFocused:Connect(function()
                self._focused = true
            end)

            self._storeConn = self._store:OnChanged("Striker.AutoDribble", function(val)
                self:SetEnabled(val == true)
            end)

            if self._store:Get("Striker.AutoDribble") == true then
                task.defer(function()
                    if self._alive and self._store:Get("Striker.AutoDribble") == true then
                        self:SetEnabled(true)
                    end
                end)
            end

            return self
        end

        function DmcAutoDribble:SetIgnoreInputFn(fn)
            self._ignoreInputFn = fn
        end

        function DmcAutoDribble:GetStatus()
            return self._status
        end

        function DmcAutoDribble:GetStats()
            return self._stats
        end

        function DmcAutoDribble:_loadModules()
            local P = GameModules.Paths
            local N = self._N or {}
            local needed = {
                Controls = P.Controls,
                Input = P.LibrariesInput,
                Tackle = P.SlideTackle,
                Sprint = P.ClientSprint,
                Shoot = P.ClientShoot,
                ChargeState = P.ActionChargeState,
                Effects = P.ClientTackleEffects,
                KickCore = P.KickCore,
                Power = P.KickPowerups,
                Dodge = P.Dodge,
                ClientDodge = P.ClientDodge,
                Renderer = P.ClientBallRenderer,
                Motion = P.CharacterMotion,
                Actors = P.Actors,
                Teams = P.ClientActorTeams,
                Match = P.MatchSettings,
                Controllers = P.CharacterControllers,
                Freeze = P.ClientKickoffFreeze,
                Replay = P.ClientGoalReplay,
                Hitboxes = P.HitboxSettings,
            }
            for k, path in pairs(needed) do
                if not N[k] then
                    N[k] = GameModules.Get(path, true)
                end
            end
            self._N = N

            for _, item in ipairs({
                { N.Controls, "CreateInput" },
                { N.Controls, "IsInput" },
                { N.Controls, "IsAvailable" },
                { N.Controls, "IsOnCooldown" },
                { N.Controls, "IsActive" },
                { N.Input, "ShouldIgnoreKeybind" },
                { N.Tackle, "GetSlidingUntil" },
                { N.Tackle, "GetMaximumTravelBetween" },
                { N.Sprint, "CanSpendStamina" },
                { N.Shoot, "IsCharging" },
                { N.ChargeState, "IsCharging" },
                { N.Effects, "GetObservedChargeFill" },
                { N.KickCore, "GetMinimumReleaseDelaySeconds" },
                { N.Power, "GetChargeConstants" },
                { N.ClientDodge, "HandleInputBegan" },
                { N.ClientDodge, "IsDribbling" },
                { N.ClientDodge, "UpdateControlState" },
                { N.ClientDodge, "SetOwnerUserId" },
            }) do
                assert(item[1] and type(item[1][item[2]]) == "function", "Missing native dribble API: " .. item[2])
            end
            assert(N.Dodge and finite(N.Dodge.Constants.StaminaCost), "Missing dribble stamina cost")
            local box = N.Hitboxes and N.Hitboxes.Kick
            assert(box and finiteVector(box.Size) and typeof(box.CFrameOffset) == "CFrame", "Missing native kick hitbox")
        end

        function DmcAutoDribble:_currentBallId()
            local N = self._N
            if N and N.Renderer and type(N.Renderer.GetMatchBallId) == "function" then
                return N.Renderer.GetMatchBallId()
            end
            return nil
        end

        function DmcAutoDribble:_ownsBall(ch)
            local N = self._N
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            self._localPlayer = lp
            if not (N and lp) then
                return false
            end
            local owner = self._nativeOwner
            if owner and owner.character == ch and owner.ballId == self:_currentBallId()
                and owner.context == N.Motion.GetContext(ch) then
                return owner.userId == lp.UserId
            end
            return N.Renderer.GetOwnedUserId() == lp.UserId
        end

        function DmcAutoDribble:_stopWatch()
            self._queuedScan = nil
            self._nextPingSample = 0
            self._networkLead = 0
            if self._heartbeat then
                self._heartbeat:Disconnect()
                self._heartbeat = nil
            end
            if self._inputConnection then
                self._inputConnection:Disconnect()
                self._inputConnection = nil
            end
            if self._controlConnection then
                self._controlConnection:Disconnect()
                self._controlConnection = nil
            end
            self._pickupWindow = nil
            for _, conn in ipairs(self._attackConnections) do
                conn:Disconnect()
            end
            table.clear(self._attackConnections)
            for _, conn in ipairs(self._characterConnections) do
                conn:Disconnect()
            end
            table.clear(self._characterConnections)
            table.clear(self._characterIndex)
            self._characterIndexReady = false
            table.clear(self._attacks)
            if self._hookGuard then
                self._hookGuard:RestoreTag("DmcDribble")
            end
            self._nativeOwner = nil
            self._candidates = {}
            self._cachedCharacter = nil
            self._nextDiscovery = 0
        end

        function DmcAutoDribble:_stopWithError(err)
            self._enabled = false
            self._generation = self._generation + 1
            self:_stopWatch()
            self._status = "ERROR"
            self._lastError = tostring(err)
            self._stats.errors = self._stats.errors + 1
            warn("[LouisHub/DmcDribble] " .. self._lastError)
            if self._store:Get("Striker.AutoDribble") == true then
                self._store:Set("Striker.AutoDribble", false)
            end
        end

        function DmcAutoDribble:_requestScan()
            if self._queuedScan or not (self._alive and self._enabled) then
                return
            end
            local ticket = {}
            self._queuedScan = ticket
            task.defer(function()
                if self._queuedScan ~= ticket or not (self._alive and self._enabled) then
                    return
                end
                self._nextTick = os.clock() + C.Interval
                self:_runScan()
            end)
        end

        function DmcAutoDribble:_watchNativeOwner()
            local N = self._N
            if not (self._hookGuard and N and N.ClientDodge) then
                return
            end
            self._hookGuard:WrapTagged("DmcDribble", N.ClientDodge, "SetOwnerUserId", function(original)
                return function(userId, ...)
                    local previous = self._nativeOwner
                    if self._alive and self._enabled then
                        self._nativeOwner = nil
                    end
                    local result = table.pack(original(userId, ...))
                    if self._alive and self._enabled then
                        local ok = pcall(function()
                            local lp = self._localPlayer or (Players and Players.LocalPlayer)
                            local ch = lp and lp.Character
                            self._nativeOwner = ch and {
                                character = ch,
                                ballId = self:_currentBallId(),
                                context = N.Motion.GetContext(ch),
                                userId = userId,
                            } or nil
                            if self._nativeOwner and lp and userId == lp.UserId and (not previous
                                or previous.userId ~= userId or previous.character ~= ch
                                or previous.ballId ~= self._nativeOwner.ballId or previous.context ~= self._nativeOwner.context) then
                                self._pickupWindow = {
                                    character = ch,
                                    ballId = self._nativeOwner.ballId,
                                    context = self._nativeOwner.context,
                                    expires = os.clock() + C.PickupReadySeconds,
                                }
                                if not self._manualHadBall and self._manualUntil > os.clock() then
                                    self._manualUntil = 0
                                    self._stats.pickupInputResets = self._stats.pickupInputResets + 1
                                end
                                self._nextTick = 0
                                self._nextDiscovery = 0
                                self._retryAt = 0
                                self:_requestScan()
                            elseif not lp or userId ~= lp.UserId then
                                self._pickupWindow = nil
                            end
                        end)
                        if not ok then
                            self._nativeOwner = nil
                            self._stats.observerErrors = self._stats.observerErrors + 1
                        end
                    end
                    return table.unpack(result, 1, result.n)
                end
            end)
        end

        function DmcAutoDribble:_watchPickupReadiness()
            local N = self._N
            if type(N.Controls.OnStateChanged) ~= "function" then
                return
            end
            local function changed(name, field, active, available, _, cooldown)
                if self._scanning or not (self._alive and self._enabled) then
                    return
                end
                local pickup = self._pickupWindow
                if not pickup then
                    return
                end
                local lp = self._localPlayer or (Players and Players.LocalPlayer)
                local ch = lp and lp.Character
                if os.clock() > pickup.expires or ch ~= pickup.character or not ch or not ch.Parent
                    or self:_currentBallId() ~= pickup.ballId or N.Motion.GetContext(ch) ~= pickup.context then
                    self._pickupWindow = nil
                    return
                end
                local becameReady = name == "Dribble" and available == true and cooldown ~= true
                    and (field == "Available" or field == "Cooldown")
                local strikeEnded = field == "Active" and active == false
                    and (name == "Kick" or name == "Pass" or name == "Lob" or name == "RainbowFlick")
                if not (becameReady or strikeEnded) or not self:_ownsBall(ch) or N.ClientDodge.IsDribbling() then
                    return
                end
                self._stats.pickupReadinessWakes = self._stats.pickupReadinessWakes + 1
                self._nextTick = 0
                self:_requestScan()
            end

            self._controlConnection = N.Controls.OnStateChanged(function(...)
                local ok = pcall(changed, ...)
                if not ok then
                    self._stats.observerErrors = self._stats.observerErrors + 1
                end
            end)
        end

        function DmcAutoDribble:_watchCharacters()
            local function added(node)
                local model
                if node:IsA("Model") then
                    if node:FindFirstChildOfClass("Humanoid") or node:FindFirstChild("HumanoidRootPart") then
                        model = node
                    end
                elseif node:IsA("Humanoid") or (node:IsA("BasePart") and node.Name == "HumanoidRootPart") then
                    model = node.Parent
                end
                if model and model:IsA("Model") then
                    self._characterIndex[model] = true
                    self._nextDiscovery = 0
                    self._nextTick = 0
                end
            end

            table.insert(self._characterConnections, workspace.DescendantAdded:Connect(added))
            table.insert(self._characterConnections, workspace.DescendantRemoving:Connect(function(node)
                if self._characterIndex[node] then
                    self._characterIndex[node] = nil
                    self._nextDiscovery = 0
                    self._nextTick = 0
                end
            end))

            for _, node in ipairs(workspace:GetDescendants()) do
                added(node)
            end
            self._characterIndexReady = true
        end

        function DmcAutoDribble:_resolveCharacter(character)
            local N = self._N
            return character and type(N.Motion.ResolveCharacter) == "function"
                and N.Motion.ResolveCharacter(character) or character
        end

        function DmcAutoDribble:_actorFor(character, actor)
            local N = self._N
            if actor and actor ~= character and self:_resolveCharacter(actor.Character) == character then
                return actor
            end
            if type(N.Actors.GetFromCharacter) == "function" then
                actor = N.Actors.GetFromCharacter(character)
            else
                local userId = character:GetAttribute("UserId")
                actor = finite(userId) and N.Actors.GetByUserId(userId) or nil
            end
            return actor and self:_resolveCharacter(actor.Character) == character and actor or nil
        end

        function DmcAutoDribble:_characterTeam(character, actor)
            local N = self._N
            if actor then
                return N.Teams.GetActorTeamName(actor)
            end
            if type(N.Teams.GetCharacterTeamName) == "function" then
                return N.Teams.GetCharacterTeamName(character)
            end
            return N.Teams.GetActorTeamName(character)
        end

        function DmcAutoDribble:_observeAttack(kind, userId, ...)
            local N = self._N
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            if kind ~= "TackleStarted" and kind ~= "KickChargeStarted" and kind ~= "KickChargeUpdated"
                and kind ~= "KickReleased" and kind ~= "KickChargeCanceled" then
                return
            end
            if not finite(userId) or (lp and userId == lp.UserId) then
                return
            end
            local actor = N.Actors.GetByUserId(userId)
            local character = self:_resolveCharacter(actor and actor.Character)
            if not character or not character.Parent then
                return
            end

            local now = workspace:GetServerTimeNow()
            local context = N.Motion.GetContext(character)
            local state = self._attacks[character]
            if not state or state.context ~= context then
                state = { context = context }
                self._attacks[character] = state
            end

            local started = select(7, ...)
            if kind == "TackleStarted" then
                if not finite(started) then return end
                if started > now or now - started > N.Tackle.Constants.HitboxDelaySeconds + N.Tackle.Constants.HitboxSeconds then
                    return
                end
                if state.slideStarted and started <= state.slideStarted then return end
                state.slideStarted = started
                state.slideDirection = attackDirection(select(2, ...))
            else
                local actionId, presentationId, sequence = select(9, ...), select(11, ...), select(13, ...)
                local previous = state.kick
                if previous then
                    if finite(presentationId) and finite(previous.presentationId) then
                        if presentationId < previous.presentationId then return end
                    elseif actionId ~= nil and previous.actionId ~= nil and actionId ~= previous.actionId
                        and kind ~= "KickChargeStarted" then
                        return
                    end
                end
                local same = previous and ((presentationId ~= nil and presentationId == previous.presentationId)
                    or (presentationId == nil and actionId ~= nil and actionId == previous.actionId))
                local terminal = kind == "KickReleased" or kind == "KickChargeCanceled"
                if same and not terminal then
                    if previous.ended then return end
                    if finite(sequence) and finite(previous.sequence) and sequence <= previous.sequence then return end
                end
                if terminal then
                    state.kick = { ended = true, actionId = actionId, presentationId = presentationId }
                else
                    local passType, charge = select(1, ...), select(3, ...)
                    if not finite(charge) or charge < 0 or not finite(started) or started > now then return end
                    if previous and finite(previous.started) and started < previous.started then return end
                    if passType ~= "Shot" then
                        state.kick = { ended = true, actionId = actionId, presentationId = presentationId }
                        return
                    end
                    local constants = N.Power.GetChargeConstants(actor, N.KickCore.Constants)
                    if not constants or not finite(constants.MaximumChargeSeconds) then return end
                    if now - started > constants.MaximumChargeSeconds + 0.25 then return end
                    state.kick = {
                        started = started,
                        charge = charge,
                        at = now,
                        actionId = actionId,
                        presentationId = presentationId,
                        sequence = sequence,
                        direction = attackDirection(select(4, ...)) or attackDirection(select(15, ...)),
                        sawCharging = N.ChargeState.IsCharging(actor) or (same and previous.sawCharging) or false,
                        expires = started + constants.MaximumChargeSeconds + 0.25,
                    }
                end
            end

            self._stats.earlyAttackSamples = self._stats.earlyAttackSamples + 1
            self._nextTick = 0
            self._nextDiscovery = 0
            self:_requestScan()
        end

        function DmcAutoDribble:_watchAttacks()
            local remotes = GameModules.GetBallCommandRemotes()
            for _, remote in ipairs(remotes) do
                table.insert(self._attackConnections, remote.OnClientEvent:Connect(function(...)
                    if not (self._alive and self._enabled) then return end
                    local ok = pcall(self._observeAttack, self, ...)
                    if not ok then
                        self._stats.observerErrors = self._stats.observerErrors + 1
                    end
                end))
            end
        end

        function DmcAutoDribble:_discover(ch)
            local seen, list = {}, {}
            local function add(character, actor)
                character = self:_resolveCharacter(character)
                if not character or character == ch or seen[character] then return end
                seen[character] = true
                list[#list + 1] = { character = character, actor = self:_actorFor(character, actor) }
            end
            if Players then
                for _, player in ipairs(Players:GetPlayers()) do
                    add(player.Character, player)
                end
            end
            for character in pairs(self._characterIndex) do
                if character:IsDescendantOf(workspace) then
                    add(character)
                end
            end
            for character in pairs(self._attacks) do
                if character.Parent then
                    add(character)
                end
            end
            if not self._characterIndexReady then
                local folder = workspace:FindFirstChild("Characters")
                local function children(container)
                    if not container then return end
                    for _, child in ipairs(container:GetChildren()) do
                        if child:IsA("Model") then add(child) end
                    end
                end
                children(folder)
                children(folder and folder:FindFirstChild("NPCs"))
            end
            self._candidates = list
            self._cachedCharacter = ch
            self._nextDiscovery = os.clock() + C.DiscoverySeconds
        end

        function DmcAutoDribble:_alignDisplayedMotion(character, cf, velocity, slideAge, slideDirection)
            local N = self._N
            local motion = N.Motion
            if type(motion.GetDisplayDelaySeconds) ~= "function"
                or (type(motion.GetSimulationRoot) == "function" and motion.GetSimulationRoot(character)) then
                return cf, 0
            end
            local delay = motion.GetDisplayDelaySeconds(character)
            if not finite(delay) or delay <= 0 then
                return cf, 0
            end
            delay = math.min(delay, C.MaximumDisplayLead)
            local displacement = velocity * delay
            if slideAge then
                local direction = slideDirection or flatVec(velocity)
                if not slideDirection and direction.Magnitude < 1 then
                    direction = flatVec(cf.LookVector)
                end
                if direction.Magnitude > 1e-5 then
                    local constants = N.Tackle.Constants
                    local motionSeconds = math.min(delay, slideAge)
                    local travel = N.Tackle.GetMaximumTravelBetween(
                        slideAge - motionSeconds,
                        slideAge,
                        constants.StartupDashDistance,
                        constants.Distance
                    )
                    displacement = flatVec(velocity) * (delay - motionSeconds)
                        + direction.Unit * travel
                        + Vector3.new(0, velocity.Y * delay, 0)
                end
            end
            return cf + displacement, delay
        end

        function DmcAutoDribble:_contactEnvelope(rootCF, box, observedPosition, ownCF, ownSize)
            local extent = Vector3.new(C.Padding, C.Padding, C.Padding)
            if ownCF and finiteVector(ownSize) and ownSize.X > 0 and ownSize.Y > 0 and ownSize.Z > 0 then
                local attackCF = rootCF * box.CFrameOffset
                local right = attackCF:VectorToObjectSpace(ownCF.RightVector) * (ownSize.X * 0.5)
                local up = attackCF:VectorToObjectSpace(ownCF.UpVector) * (ownSize.Y * 0.5)
                local forward = attackCF:VectorToObjectSpace(ownCF.LookVector) * (ownSize.Z * 0.5)
                extent = Vector3.new(
                    math.max(C.Padding, math.abs(right.X) + math.abs(up.X) + math.abs(forward.X)),
                    math.max(C.Padding, math.abs(right.Y) + math.abs(up.Y) + math.abs(forward.Y)),
                    math.max(C.Padding, math.abs(right.Z) + math.abs(up.Z) + math.abs(forward.Z))
                )
            end
            local half = box.Size * 0.5 + extent
            if observedPosition then
                local delta = observedPosition - rootCF.Position
                local offset = (rootCF * box.CFrameOffset):VectorToObjectSpace(delta)
                half = half + Vector3.new(math.abs(offset.X), math.abs(offset.Y), math.abs(offset.Z)) * 0.5
                rootCF = rootCF + delta * 0.5
            end
            return rootCF, half
        end

        function DmcAutoDribble:_reactionLead()
            local clock = os.clock()
            if clock >= self._nextPingSample then
                self._nextPingSample = clock + C.PingSampleSeconds
                local lp = self._localPlayer or (Players and Players.LocalPlayer)
                local ok, ping = pcall(function()
                    return lp:GetNetworkPing()
                end)
                self._networkLead = (ok and finite(ping) and ping >= 0) and math.min(ping * 0.5, C.MaximumNetworkLead) or 0
            end
            return self._networkLead
        end

        function DmcAutoDribble:_contactTime(ownCF, ownVelocity, otherCF, otherVelocity, age, slideDirection, observedPosition, ownSize, horizon)
            local N = self._N
            local constants = N.Tackle.Constants
            local first = math.max(0, constants.HitboxDelaySeconds - age)
            local last = math.min(horizon or C.Lookahead, constants.HitboxDelaySeconds + constants.HitboxSeconds - age)
            if last < first then return nil end

            local direction = slideDirection or flatVec(otherVelocity)
            if not slideDirection and direction.Magnitude < 1 then
                direction = flatVec(otherCF.LookVector)
            end
            if direction.Magnitude < 1e-5 then return nil end
            direction = direction.Unit

            local box = N.Hitboxes.SlideTackle
            local facing = CFrame.lookAt(otherCF.Position, otherCF.Position + direction)
            local half
            facing, half = self:_contactEnvelope(facing, box, observedPosition, ownCF, ownSize)

            local function point(t)
                local travel = N.Tackle.GetMaximumTravelBetween(age, age + t, constants.StartupDashDistance, constants.Distance)
                local rootCF = facing + direction * travel
                return (rootCF * box.CFrameOffset):PointToObjectSpace(ownCF.Position + ownVelocity * t)
            end

            local previous = point(first)
            if segmentBox(previous, previous, half) then return first end
            local steps = math.max(1, math.ceil((last - first) / C.Step))
            for i = 1, steps do
                local t = first + (last - first) * i / steps
                local current = point(t)
                if segmentBox(previous, current, half) then return t end
                previous = current
            end
            return nil
        end

        function DmcAutoDribble:_kickWindow(candidate, horizon)
            local N = self._N
            local other = candidate.character
            local actor = self:_actorFor(other, candidate.actor)
            if not actor or not finite(actor.UserId) or N.Match.IsGoalkeeperCharacter(other) then
                return nil
            end
            local charging = N.ChargeState.IsCharging(actor)
            local fill, compact = N.Effects.GetObservedChargeFill(actor.UserId)
            local attack = self._attacks[other]
            local early = attack and attack.context == N.Motion.GetContext(other) and attack.kick
            if early then
                local now = workspace:GetServerTimeNow()
                if early.ended or now > early.expires then return nil end
                if charging then
                    early.sawCharging = true
                elseif early.sawCharging and now - early.at > C.ChargeStateGrace then
                    return nil
                end
                local constants = N.Power.GetChargeConstants(actor, N.KickCore.Constants)
                local maximum = constants and constants.MaximumChargeSeconds
                if not finite(maximum) or maximum <= 0 then return nil end
                fill = math.clamp(math.max(now - early.started, early.charge + now - early.at) / maximum, 0, 1)
                compact = false
            elseif not charging then
                return nil
            end

            if not finite(fill) or fill < 0 or fill > 1 or compact ~= false then
                if fill == nil then
                    self._stats.kickStateWithoutPresentation = self._stats.kickStateWithoutPresentation + 1
                end
                return nil
            end

            local constants = N.Power.GetChargeConstants(actor, N.KickCore.Constants)
            local maximum = constants and constants.MaximumChargeSeconds
            if not finite(maximum) or maximum <= 0 then return nil end
            local first = N.KickCore.GetMinimumReleaseDelaySeconds(fill * maximum, constants)
            if not finite(first) or first < 0 or first > (horizon or C.KickLookahead) then return nil end
            return { first = first, fill = fill, direction = early and early.direction or nil }
        end

        function DmcAutoDribble:_kickContactTime(ownCF, ownVelocity, otherCF, otherVelocity, first, direction, observedPosition, ownSize, horizon)
            local N = self._N
            local box = N.Hitboxes.Kick
            local last = horizon or C.KickLookahead
            if last < first then return nil end

            if direction then
                otherCF = CFrame.lookAt(otherCF.Position, otherCF.Position + direction)
            end
            local half
            otherCF, half = self:_contactEnvelope(otherCF, box, observedPosition, ownCF, ownSize)

            local function point(t)
                local rootCF = otherCF + otherVelocity * t
                return (rootCF * box.CFrameOffset):PointToObjectSpace(ownCF.Position + ownVelocity * t)
            end

            local previous = point(first)
            if segmentBox(previous, previous, half) then return first end
            local steps = math.max(1, math.ceil((last - first) / C.Step))
            for i = 1, steps do
                local t = first + (last - first) * i / steps
                local current = point(t)
                if segmentBox(previous, current, half) then return t end
                previous = current
            end
            return nil
        end

        function DmcAutoDribble:_eligible()
            local N = self._N
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            self._localPlayer = lp
            if not (self._alive and self._enabled) then return nil, "OFF" end
            if not self._focused then return nil, "UNFOCUSED" end
            if GuiService and GuiService.MenuIsOpen then return nil, "MENU OPEN" end
            if N.Input.ShouldIgnoreKeybind(false) then return nil, "TEXT / KEYBIND" end
            if os.clock() < self._manualUntil then return nil, "MANUAL INPUT" end

            local ch = lp and lp.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            local root = ch and ch:FindFirstChild("HumanoidRootPart")
            if not ch or not ch.Parent or not root or not hum or hum.Health <= 0 then return nil, "WAITING" end
            if N.Match.IsGoalkeeperCharacter(ch) then return nil, "GK ROLE" end
            if N.Freeze and N.Freeze.IsFrozen and N.Freeze.IsFrozen() then return nil, "FROZEN" end
            if N.Replay and N.Replay.IsActive and N.Replay.IsActive() then return nil, "REPLAY" end
            if N.Controllers.IsSuspended(ch) then return nil, "RECOVERING" end
            if not self:_ownsBall(ch) then return nil, "NO BALL" end
            if N.Shoot.IsCharging() then return nil, "SHOOTING" end
            for _, name in ipairs({ "Kick", "Pass", "Lob", "RainbowFlick" }) do
                if N.Controls.IsActive(name) then return nil, "STRIKING" end
            end
            if N.ClientDodge.IsDribbling() then return nil, "DRIBBLING" end
            if not N.Controllers.IsLanded(ch, hum) then return nil, "MOVING" end
            if not N.Controls.IsAvailable("Dribble") or N.Controls.IsOnCooldown("Dribble") then return nil, "COOLDOWN / BLOCKED" end
            if not N.Sprint.CanSpendStamina(N.Dodge.Constants.StaminaCost, true) then return nil, "LOW STAMINA" end
            if os.clock() < self._retryAt then return nil, "RETRY WAIT" end
            return ch, root
        end

        function DmcAutoDribble:_tick()
            local N = self._N
            local lp = self._localPlayer or (Players and Players.LocalPlayer)
            local character = lp and lp.Character
            if character and character.Parent and self:_ownsBall(character) and not N.ClientDodge.IsDribbling() then
                N.ClientDodge.UpdateControlState()
            end

            local ch, rootOrReason = self:_eligible()
            if not ch then
                self._stats.blockedTicks = self._stats.blockedTicks + 1
                if rootOrReason == "COOLDOWN / BLOCKED" then
                    if N.Controls.IsOnCooldown("Dribble") then
                        local remaining = type(N.Controls.GetCooldownRemaining) == "function"
                            and N.Controls.GetCooldownRemaining("Dribble") or nil
                        self._status = finite(remaining) and string.format("COOLDOWN %.1fs", math.max(0, remaining)) or "COOLDOWN"
                    else
                        self._status = "NOT READY"
                    end
                else
                    self._status = rootOrReason
                end
                return
            end

            self._stats.readyTicks = self._stats.readyTicks + 1
            local root = rootOrReason
            local team = N.Teams.GetActorTeamName(lp)
            local opposing = N.Match.Constants.TeamDisplayNames[team] and N.Match.GetOpposingTeamName(team)
            if not opposing then
                self._status = "WAITING FOR OPPONENT"
                return
            end

            local context = N.Motion.GetContext(ch)
            local ownCF = N.Motion.GetCFrame(ch) or root.CFrame
            local velocity = N.Motion.GetVelocity(ch) or root.AssemblyLinearVelocity
            if not finiteVector(ownCF.Position) or not finiteVector(velocity) then return end
            if self._cachedCharacter ~= ch or os.clock() >= self._nextDiscovery then
                self:_discover(ch)
            end

            self._stats.scans = self._stats.scans + 1
            self._status = "WATCHING"

            local lead = self:_reactionLead()
            local tackleHorizon, kickHorizon = C.Lookahead + lead, C.KickLookahead + lead
            local now, best = workspace:GetServerTimeNow(), nil

            for _, candidate in ipairs(self._candidates) do
                local other = candidate.character
                candidate.actor = self:_actorFor(other, candidate.actor)
                if other.Parent and N.Motion.GetContext(other) == context
                    and self:_characterTeam(other, candidate.actor) == opposing then

                    local untilTime = N.Tackle.GetSlidingUntil(other)
                    local constants = N.Tackle.Constants
                    local attack = self._attacks[other]
                    if attack and attack.context == context and attack.slideStarted then
                        untilTime = math.max(finite(untilTime) and untilTime or 0, attack.slideStarted + constants.TotalMotionSeconds)
                    end
                    local age = finite(untilTime) and (now - (untilTime - constants.TotalMotionSeconds)) or nil
                    local hitboxEndsAt = constants.HitboxDelaySeconds + constants.HitboxSeconds
                    local sliding = age ~= nil and age >= 0 and age <= hitboxEndsAt
                    local slideDirection = sliding and attack and attack.context == context and attack.slideStarted
                        and math.abs(untilTime - (attack.slideStarted + constants.TotalMotionSeconds)) < 1e-4
                        and attack.slideDirection or nil

                    local kick = self:_kickWindow(candidate, kickHorizon)
                    if sliding or kick then
                        local hum = other:FindFirstChildOfClass("Humanoid")
                        local otherRoot = other:FindFirstChild("HumanoidRootPart")
                        if hum and hum.Health > 0 and otherRoot then
                            local otherCF = N.Motion.GetCFrame(other) or otherRoot.CFrame
                            local otherVelocity = N.Motion.GetVelocity(other) or otherRoot.AssemblyLinearVelocity
                            if finiteVector(otherCF.Position) and finiteVector(otherVelocity)
                                and (otherCF.Position - ownCF.Position).Magnitude <= C.Range then
                                local observedPosition = otherCF.Position
                                local displayLead
                                otherCF, displayLead = self:_alignDisplayedMotion(other, otherCF, otherVelocity, sliding and age or nil, slideDirection)
                                if displayLead > 0 then
                                    self._stats.motionAligned = self._stats.motionAligned + 1
                                end
                                local uncertainPosition = displayLead > 0 and observedPosition or nil
                                local eta = sliding and self:_contactTime(ownCF, velocity, otherCF, otherVelocity, age, slideDirection, uncertainPosition, root.Size, tackleHorizon) or nil
                                local kickEta = kick and self:_kickContactTime(ownCF, velocity, otherCF, otherVelocity, kick.first, kick.direction, uncertainPosition, root.Size, kickHorizon) or nil
                                local reason = "tackle"
                                if kickEta and (not eta or kickEta < eta) then
                                    eta, reason = kickEta, "kick"
                                end
                                local distance = flatVec(otherCF.Position - ownCF.Position).Magnitude
                                if eta and (not best or eta < best.eta or (eta == best.eta and distance < (best.distance or math.huge))) then
                                    best = { character = other, eta = eta, distance = distance, reason = reason }
                                end
                            end
                        end
                    end
                end
            end

            if not best or not self:_eligible() then return end

            self._stats.threats = self._stats.threats + 1
            local input = N.Controls.CreateInput("Dribble")
            assert(input and N.Controls.IsInput("Dribble", input), "Native dribble binding unavailable")
            self._retryAt = os.clock() + C.RetrySeconds
            self._stats.attempts = self._stats.attempts + 1

            N.ClientDodge.HandleInputBegan(input, false)
            local started = N.ClientDodge.IsDribbling() == true
            if started then
                self._pickupWindow = nil
                self._stats.started = self._stats.started + 1
                if best.reason == "kick" then
                    self._stats.kickTriggers = self._stats.kickTriggers + 1
                else
                    self._stats.tackleTriggers = self._stats.tackleTriggers + 1
                end
            else
                self._stats.nativeBlocked = self._stats.nativeBlocked + 1
            end
            self._status = started and "DRIBBLING" or "NATIVE BLOCKED"
        end

        function DmcAutoDribble:_runScan()
            self._queuedScan = nil
            local start = os.clock()
            self._scanning = true
            local ok, err = pcall(self._tick, self)
            self._scanning = false
            self._stats.maxTickMs = math.max(self._stats.maxTickMs, (os.clock() - start) * 1000)
            if not ok then
                self:_stopWithError(err)
            end
        end

        function DmcAutoDribble:SetEnabled(value)
            value = value == true
            self._generation = self._generation + 1
            local request = self._generation

            if not value then
                self._enabled = false
                self:_stopWatch()
                self._status = "OFF"
                return true
            end

            if not self._alive or self._loading then return false end
            if self._enabled then return true end

            self._loading = true
            local ok, err = pcall(self._loadModules, self)
            self._loading = false
            if request ~= self._generation or not self._alive then return false end
            if not ok then
                self:_stopWithError(err)
                return false
            end

            self._enabled = true
            self._status = "WATCHING"
            self._nextTick = 0

            local connected, connErr = pcall(function()
                self:_watchNativeOwner()
                self:_watchPickupReadiness()
                self:_watchCharacters()
                self:_watchAttacks()

                local N = self._N
                self._inputConnection = UserInputService.InputBegan:Connect(function(input, processed)
                    if not self._enabled then return end
                    local checked, inputErr = pcall(function()
                        if N.Input.ShouldIgnoreKeybind(processed)
                            or (self._ignoreInputFn and self._ignoreInputFn(input)) then
                            return
                        end
                        for _, name in ipairs({ "Kick", "Pass", "Lob", "RainbowFlick", "Dribble", "Tackle", "Jump" }) do
                            if N.Controls.IsInput(name, input) then
                                self._manualUntil = os.clock() + C.ManualGrace
                                local lp = self._localPlayer or (Players and Players.LocalPlayer)
                                local ch = lp and lp.Character
                                self._manualHadBall = ch ~= nil and self:_ownsBall(ch)
                                break
                            end
                        end
                    end)
                    if not checked then
                        self:_stopWithError(inputErr)
                    end
                end)

                self._heartbeat = RunService.Heartbeat:Connect(function()
                    local start = os.clock()
                    if not (self._alive and self._enabled) or start < self._nextTick then
                        return
                    end
                    if self._nextTick == 0 then
                        self._nextTick = start + C.Interval
                    else
                        self._nextTick = self._nextTick + (math.floor((start - self._nextTick) / C.Interval) + 1) * C.Interval
                    end
                    self:_runScan()
                end)
            end)

            if not connected then
                self:_stopWithError(connErr)
                return false
            end
            return true
        end

        function DmcAutoDribble:Destroy()
            if not self._alive then
                return
            end
            self._alive = false
            self:SetEnabled(false)
            if self._storeConn then self._storeConn:Disconnect(); self._storeConn = nil end
            if self._focusLostConn then self._focusLostConn:Disconnect(); self._focusLostConn = nil end
            if self._focusGainConn then self._focusGainConn:Disconnect(); self._focusGainConn = nil end
        end

        return DmcAutoDribble
    end)

    --========================================================================
    -- MODULE: Automation/StrikerController
    --========================================================================
    LouisHub.Define("Automation/StrikerController", function()
        local StrikerController = {}
        StrikerController.__index = StrikerController

        function StrikerController.new(store, matchBridge, ballBridge, playerBridge, engines, dispatcher, dmcDribble)
            return setmetatable({
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _dispatcher = dispatcher,
                _dmcDribble = dmcDribble,
                _flickComboActive = false,
                _flickComboExpiresAt = 0,
                _flickTriggeredAt = 0,
                _lastStatus = "Idle",
            }, StrikerController)
        end

        function StrikerController:TriggerFlickCombo()
            if self._match:IsGoalkeeper() then
                return false
            end
            if not self._ball:IsLocalOwner() then
                return false
            end
            if not self._player:CanUseRainbowFlick() then
                return false
            end
            local ok = self._dispatcher:TriggerRainbowFlick()
            if ok then
                self._flickComboActive = true
                self._flickTriggeredAt = os.clock()
                self._flickComboExpiresAt = os.clock() + 1.8
                self._lastStatus = "FlickCombo: Popped"
                return true
            end
            return false
        end

        function StrikerController:IsFlickComboActive()
            return self._flickComboActive and os.clock() < self._flickComboExpiresAt
        end

        function StrikerController:GetStatus()
            if self._store:Get("Striker.AutoDribble") == true and self._dmcDribble then
                local ds = self._dmcDribble:GetStatus()
                if ds == "DRIBBLING" or ds == "NATIVE BLOCKED" then
                    return "Dribble: " .. ds
                end
            end
            return self._lastStatus
        end

        function StrikerController:Step(actorsSnapshot)
            if self._match:IsGoalkeeper() or self._match:IsKickoffFrozen() then
                self._flickComboActive = false
                self._lastStatus = self._match:IsGoalkeeper() and "GK Role" or "Kickoff"
                return
            end

            if self._player:IsRagdolled() or self._player:IsStunned() then
                self._flickComboActive = false
                self._lastStatus = "Ragdolled/Stunned"
                return
            end

            local cfg = self._store:Get("Striker")
            local visCfg = self._store:Get("Visuals")
            local ballSnap = self._ball:GetSnapshot()

            if cfg.PassLaneRadar and ballSnap.IsLocalOwner then
                self._engines.PassLane:Evaluate(actorsSnapshot)
            end

            local needMarkerOrGuide = visCfg and (visCfg.ShowGoalTargetMarker or (ballSnap.IsLocalOwner and cfg.CurveGuide))
            local monkeyPatchOn = self._store:Get("Meta.MonkeyPatchMode") == true
            local shouldSolvePreview = ballSnap.IsLocalOwner or self._flickComboActive or cfg.AutoVolley or needMarkerOrGuide

            local shotSolution = nil
            if shouldSolvePreview then
                shotSolution = self._engines.GoalSolver:SolveBestShot(cfg, actorsSnapshot, {
                    MaxAge = ballSnap.IsLocalOwner and 0.06 or 0.14,
                    SkipCalibration = not (ballSnap.IsLocalOwner or monkeyPatchOn),
                })
            end

            if self._flickComboActive then
                if os.clock() > self._flickComboExpiresAt or (ballSnap.OwnerUserId and not ballSnap.IsLocalOwner) then
                    self._flickComboActive = false
                elseif not ballSnap.IsLocalOwner and (os.clock() - self._flickTriggeredAt >= 0.14) then
                    local volleyEval = self._engines.Volley:Evaluate(cfg)
                    if volleyEval then
                        if volleyEval.IsLanded and cfg.AllowBicycleShot then
                            self._dispatcher:TriggerJump()
                            self._lastStatus = "FlickCombo: Jump"
                        end
                        if not self._player:IsChargingKickOrPass() and not self._dispatcher:IsShooting() then
                            local vSol = self._engines.GoalSolver:SolveBestShot(cfg, actorsSnapshot, { Force = true })
                            if vSol and self._dispatcher:ExecuteShot(vSol, true) then
                                self._flickComboActive = false
                                self._lastStatus = "FlickCombo: BicycleShot!"
                                return
                            end
                        end
                    end
                end
            end

            if cfg.AutoVolley and not ballSnap.IsLocalOwner then
                local volleyEval = self._engines.Volley:Evaluate(cfg)
                if volleyEval and volleyEval.IsAvailable then
                    local distOk = true
                    if shotSolution and shotSolution.GoalMouth then
                        local maxVDist = math.min(cfg.VolleyMaxDistance or 85, 100)
                        distOk = shotSolution.Zone.Distance <= maxVDist
                    end

                    if distOk and not self._player:IsChargingKickOrPass() and not self._dispatcher:IsShooting() then
                        if volleyEval.RecommendedAction == "JumpForBicycle" then
                            self._dispatcher:TriggerJump()
                            self._lastStatus = "AutoVolley: Jumping"
                            return
                        elseif volleyEval.RecommendedAction == "Headbutt" then
                            local headSol = self._engines.GoalSolver:SolveBestShot({
                                ShotPlacement = cfg.VolleyPlacement or cfg.ShotPlacement,
                                PowerMode = "Adaptive",
                                AutoCurveBypass = false,
                                HardCapDistance = 100,
                                MinShootDistance = 0,
                                MaxShootDistance = 100,
                                RangeMode = "Custom",
                            }, actorsSnapshot, { Force = true })
                            if headSol then
                                self._dispatcher:AimCameraAtPoint(headSol.TargetPosition)
                            end
                            if self._dispatcher:TriggerHeadbutt() then
                                self._lastStatus = "AutoHeadbutt!"
                                return
                            end
                        else
                            local vSol = self._engines.GoalSolver:SolveBestShot({
                                ShotPlacement = cfg.VolleyPlacement or cfg.ShotPlacement,
                                PowerMode = cfg.PowerMode,
                                ManualPowerPercent = cfg.ManualPowerPercent,
                                AutoCurveBypass = cfg.AutoCurveBypass,
                                AntiGKMinMarginStuds = cfg.AntiGKMinMarginStuds,
                                HardCapDistance = 100,
                                MinShootDistance = 0,
                                MaxShootDistance = cfg.VolleyMaxDistance or 85,
                                RangeMode = "Custom",
                            }, actorsSnapshot, { Force = true })
                            if vSol and self._dispatcher:ExecuteShot(vSol, true) then
                                self._lastStatus = "AutoVolley: " .. volleyEval.RecommendedAction
                                return
                            end
                        end
                    end
                end
            end

            if cfg.AutoShoot and ballSnap.IsLocalOwner and shotSolution and not self._flickComboActive then
                if not self._player:IsDribbling() and not self._player:IsChargingKickOrPass() and not self._dispatcher:IsShooting() then
                    if shotSolution.Zone.InRange then
                        if cfg.AntiBlockGate and shotSolution.Blocked and shotSolution.BlockKind ~= "Barricade" then
                            self._lastStatus = "Held (" .. tostring(shotSolution.BlockKind) .. " blocking)"
                            return
                        end

                        if cfg.AntiGKReachCheck and shotSolution.GKSaveMargin and shotSolution.GKSaveMargin < 1.5 and shotSolution.Zone.Distance > 20 then
                            self._lastStatus = string.format("Held (GK Covering %.1fst)", shotSolution.GKSaveMargin)
                            return
                        end

                        local mode = cfg.ShotMode or "SmartAuto"
                        if mode == "FlickBicycle" then
                            if self:TriggerFlickCombo() then
                                return
                            end
                        elseif mode == "SmartAuto" then
                            local defenderAhead = shotSolution.BlockKind == "Defender"
                            if defenderAhead and shotSolution.Zone.Distance > (cfg.QuickSnapDistance or 16) and self._player:CanUseRainbowFlick() then
                                if self:TriggerFlickCombo() then
                                    return
                                end
                            end
                        end

                        local freshSol = self._engines.GoalSolver:SolveBestShot(cfg, actorsSnapshot, { Force = true })
                        if freshSol and self._dispatcher:ExecuteShot(freshSol, false) then
                            self._lastStatus = string.format("Shoot %s (%.0fst | +%.1f)",
                                tostring(freshSol.TargetLabel or cfg.ShotPlacement),
                                freshSol.Zone.Distance,
                                freshSol.GKSaveMargin or 0
                            )
                            return
                        end
                    else
                        self._lastStatus = shotSolution.Zone.Reason or "OutOfRange"
                    end
                end
            elseif shotSolution then
                if not shotSolution.Zone.InRange then
                    self._lastStatus = shotSolution.Zone.Zone
                elseif shotSolution.Blocked then
                    self._lastStatus = "Lane Blocked"
                elseif shotSolution.IsGKReachable then
                    self._lastStatus = string.format("Tight Corner (%.0fst)", shotSolution.Zone.Distance)
                else
                    self._lastStatus = string.format("Open Corner (%.0fst)", shotSolution.Zone.Distance)
                end
            elseif cfg.AutoDribble and self._dmcDribble then
                self._lastStatus = "Dribble: " .. tostring(self._dmcDribble:GetStatus())
            else
                self._lastStatus = "Idle"
            end
        end

        return StrikerController
    end)

    --========================================================================
    -- MODULE: Automation/GoalkeeperController (Connects DmcGK + Advisor HUD)
    --========================================================================
    LouisHub.Define("Automation/GoalkeeperController", function()
        local GoalkeeperController = {}
        GoalkeeperController.__index = GoalkeeperController

        function GoalkeeperController.new(store, matchBridge, ballBridge, engines)
            return setmetatable({
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _engines = engines,
                _lastStatus = "Idle",
            }, GoalkeeperController)
        end

        function GoalkeeperController:TriggerSmartDive()
            if not self._match:IsGoalkeeper() then
                return false
            end
            return self._engines.DmcGK:TriggerManualSmartDive()
        end

        function GoalkeeperController:GetStatus()
            return self._lastStatus
        end

        function GoalkeeperController:Step(dt)
            self._engines.DmcGK:Step(dt)

            if not self._match:IsGoalkeeper() then
                self._lastStatus = "Outfield"
                self._engines.Goalkeeper:EvaluateTelemetry(self._store:Get("Goalkeeper"), nil)
                return
            end

            local cfg = self._store:Get("Goalkeeper")
            local dmcInfo = self._engines.DmcGK:GetTelemetryInfo()
            local analysis = self._engines.Goalkeeper:EvaluateTelemetry(cfg, dmcInfo)

            if self._ball:IsLocalOwner() and cfg.ClearGuard and analysis then
                local rem = math.max(0, (analysis.ForcedClearMax or 5) - (analysis.OwnedElapsed or 0))
                self._lastStatus = string.format("ClearTimer: %.1fs", rem)
                return
            end

            if dmcInfo and dmcInfo.DisplayStatus and dmcInfo.DisplayStatus ~= "OFF" then
                self._lastStatus = dmcInfo.DisplayStatus
            elseif analysis and analysis.PreShotThreat then
                self._lastStatus = string.format("PreShot Alert (%.1fs)", analysis.PreShotThreat.ETA)
            else
                self._lastStatus = "Guarding Goal"
            end
        end

        return GoalkeeperController
    end)

    --========================================================================
    -- MODULE: Visuals/TrajectoryOverlay3D
    --========================================================================
    LouisHub.Define("Visuals/TrajectoryOverlay3D", function(Require)
        local Janitor = Require("Core/Janitor")

        local TrajectoryOverlay3D = {}
        TrajectoryOverlay3D.__index = TrajectoryOverlay3D

        local MAX_SEGMENTS = 32
        local MAX_BOUNCES = 3

        function TrajectoryOverlay3D.new(store, matchBridge, ballBridge, playerBridge, engines)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _folder = nil,
                _segments = {},
                _bounceRings = {},
                _landingRing = nil,
                _targetMarker = nil,
                _gkThreatMarker = nil,
                _gkDiveBeam = nil,
            }, TrajectoryOverlay3D)
            self:_initPool()
            return self
        end

        function TrajectoryOverlay3D:_makePart(name, shape, size, color)
            local p = Instance.new("Part")
            p.Name = name
            p.Shape = shape
            p.Size = size
            p.Material = Enum.Material.Neon
            p.Color = color
            p.Transparency = 1
            p.Anchored = true
            p.CanCollide = false
            p.CanQuery = false
            p.CanTouch = false
            p.CastShadow = false
            p.Parent = self._folder
            return p
        end

        function TrajectoryOverlay3D:_initPool()
            local folder = Instance.new("Folder")
            folder.Name = "LouisHub_3DOverlay"
            local cam = workspace.CurrentCamera
            folder.Parent = cam or workspace
            self._folder = folder
            self._janitor:Add(folder, "Destroy")

            for i = 1, MAX_SEGMENTS do
                self._segments[i] = self:_makePart("ArcSeg_" .. i, Enum.PartType.Block, Vector3.new(0.14, 0.14, 1), Color3.fromRGB(64, 196, 255))
            end
            for i = 1, MAX_BOUNCES do
                local ring = self:_makePart("Bounce_" .. i, Enum.PartType.Cylinder, Vector3.new(0.1, 2.2, 2.2), Color3.fromRGB(255, 190, 64))
                self._bounceRings[i] = ring
            end
            self._landingRing = self:_makePart("LandingRing", Enum.PartType.Cylinder, Vector3.new(0.12, 3.4, 3.4), Color3.fromRGB(80, 255, 140))
            self._targetMarker = self:_makePart("GoalTarget", Enum.PartType.Ball, Vector3.new(1.5, 1.5, 1.5), Color3.fromRGB(64, 255, 160))
            self._gkThreatMarker = self:_makePart("GkThreat", Enum.PartType.Ball, Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(255, 72, 72))
            self._gkDiveBeam = self:_makePart("GkDiveDir", Enum.PartType.Block, Vector3.new(0.22, 0.14, 8), Color3.fromRGB(72, 240, 160))
        end

        function TrajectoryOverlay3D:_hideAll()
            for i = 1, MAX_SEGMENTS do
                if self._segments[i].Transparency ~= 1 then
                    self._segments[i].Transparency = 1
                end
            end
            for i = 1, MAX_BOUNCES do
                if self._bounceRings[i].Transparency ~= 1 then
                    self._bounceRings[i].Transparency = 1
                end
            end
            if self._landingRing.Transparency ~= 1 then
                self._landingRing.Transparency = 1
            end
            if self._targetMarker.Transparency ~= 1 then
                self._targetMarker.Transparency = 1
            end
            if self._gkThreatMarker.Transparency ~= 1 then
                self._gkThreatMarker.Transparency = 1
            end
            if self._gkDiveBeam.Transparency ~= 1 then
                self._gkDiveBeam.Transparency = 1
            end
        end

        function TrajectoryOverlay3D:_renderArcPoints(points, color)
            if not points or #points < 2 then
                return
            end
            local used = 0
            local stride = math.max(1, math.floor((#points - 1) / MAX_SEGMENTS) + ((#points - 1) % MAX_SEGMENTS > 0 and 1 or 0))
            local idx = 1
            while idx < #points and used < MAX_SEGMENTS do
                local nextIdx = math.min(#points, idx + stride)
                local a = points[idx]
                local b = points[nextIdx]
                local dist = (b - a).Magnitude
                if dist > 0.05 then
                    used = used + 1
                    local seg = self._segments[used]
                    seg.Color = color
                    seg.Size = Vector3.new(0.13, 0.13, dist)
                    seg.CFrame = CFrame.lookAt((a + b) * 0.5, b)
                    seg.Transparency = 0.25
                end
                idx = nextIdx
            end
        end

        function TrajectoryOverlay3D:Render()
            local visCfg = self._store:Get("Visuals")
            local cam = workspace.CurrentCamera
            if self._folder and cam and self._folder.Parent ~= cam then
                self._folder.Parent = cam
            end

            if not visCfg or not visCfg.Trajectory3DEnabled then
                self:_hideAll()
                return
            end

            self:_hideAll()

            local ac = visCfg.AccentColor or { R = 64, G = 196, B = 255 }
            local accentColor = Color3.fromRGB(ac.R, ac.G, ac.B)
            local isGk = self._match:IsGoalkeeper()
            local ballSnap = self._ball:GetSnapshot()

            if isGk then
                local analysis = self._engines.Goalkeeper:GetLastAnalysis()
                if analysis then
                    local threat = analysis.IncomingThreat or analysis.PreShotThreat
                    if threat and threat.CrossingPosition then
                        self._gkThreatMarker.Position = threat.CrossingPosition
                        self._gkThreatMarker.Transparency = 0.2
                    end
                    local root = self._player:GetRoot()
                    if visCfg.ShowDebugOverlays and root and analysis.DiveAdvice and analysis.DiveAdvice.WorldDirection then
                        local dir = analysis.DiveAdvice.WorldDirection
                        local len = math.clamp(analysis.DiveAdvice.MissDistance or 10, 4, 14)
                        self._gkDiveBeam.Size = Vector3.new(0.22, 0.12, len)
                        self._gkDiveBeam.Color = analysis.DiveAdvice.AssistActive and Color3.fromRGB(70, 255, 160) or Color3.fromRGB(255, 200, 75)
                        local pStart = root.Position + Vector3.new(0, -1.5, 0)
                        self._gkDiveBeam.CFrame = CFrame.lookAt(pStart + dir * (len * 0.5), pStart + dir * len)
                        self._gkDiveBeam.Transparency = 0.35
                    end
                end
                if ballSnap.State and (ballSnap.Mode == "Airborne" or ballSnap.Mode == "Rolling") then
                    local traj = self._engines.Physics:SampleTrajectory(
                        ballSnap.State,
                        ballSnap.BoundaryWorld,
                        1.8,
                        0.05,
                        visCfg.TrajectoryMaxBounces or 2
                    )
                    if traj then
                        self:_renderArcPoints(traj.Points, Color3.fromRGB(255, 110, 90))
                        for i = 1, math.min(#traj.Bounces, MAX_BOUNCES) do
                            local b = traj.Bounces[i]
                            local ring = self._bounceRings[i]
                            ring.CFrame = CFrame.new(b.Position) * CFrame.Angles(0, 0, math.pi * 0.5)
                            ring.Transparency = 0.3
                        end
                        if visCfg.ShowReboundMarker and traj.Landing then
                            self._landingRing.CFrame = CFrame.new(traj.Landing.EffectPosition) * CFrame.Angles(0, 0, math.pi * 0.5)
                            self._landingRing.Transparency = 0.25
                        end
                    end
                end
                return
            end

            local shotSol = self._engines.GoalSolver:GetLastSolution()
            if visCfg.ShowGoalTargetMarker and shotSol and shotSol.TargetPosition then
                local markerPos = shotSol.CrossingPosition or shotSol.TargetPosition
                self._targetMarker.Position = markerPos
                if shotSol.Blocked then
                    self._targetMarker.Color = Color3.fromRGB(255, 90, 90)
                elseif not shotSol.Zone.InRange then
                    self._targetMarker.Color = Color3.fromRGB(255, 200, 75)
                elseif shotSol.IsGKReachable then
                    self._targetMarker.Color = Color3.fromRGB(255, 175, 65)
                else
                    self._targetMarker.Color = Color3.fromRGB(70, 255, 150)
                end
                self._targetMarker.Transparency = 0.22
            end

            if ballSnap.IsLocalOwner and self._store:Get("Striker.CurveGuide") and shotSol and shotSol.VirtualState then
                local traj = self._engines.Physics:SampleTrajectory(
                    shotSol.VirtualState,
                    ballSnap.BoundaryWorld,
                    1.6,
                    0.05,
                    visCfg.TrajectoryMaxBounces or 2
                )
                if traj then
                    local arcColor = (shotSol.Curve and shotSol.Curve ~= 0) and Color3.fromRGB(180, 120, 255) or accentColor
                    self:_renderArcPoints(traj.Points, arcColor)
                end
            elseif not ballSnap.IsLocalOwner and ballSnap.State and (ballSnap.Mode == "Airborne" or ballSnap.Mode == "Rolling") then
                local traj = self._engines.Physics:SampleTrajectory(
                    ballSnap.State,
                    ballSnap.BoundaryWorld,
                    1.8,
                    0.05,
                    visCfg.TrajectoryMaxBounces or 2
                )
                if traj then
                    self:_renderArcPoints(traj.Points, accentColor)
                    if visCfg.ShowReboundMarker and traj.Landing then
                        self._landingRing.CFrame = CFrame.new(traj.Landing.EffectPosition) * CFrame.Angles(0, 0, math.pi * 0.5)
                        self._landingRing.Transparency = 0.3
                    end
                end
            end
        end

        function TrajectoryOverlay3D:Destroy()
            self._janitor:Destroy()
        end

        return TrajectoryOverlay3D
    end)

    --========================================================================
    -- MODULE: Visuals/WorldIndicators
    --========================================================================
    LouisHub.Define("Visuals/WorldIndicators", function(Require)
        local Janitor = Require("Core/Janitor")

        local WorldIndicators = {}
        WorldIndicators.__index = WorldIndicators

        function WorldIndicators.new(store, matchBridge, ballBridge, playerBridge, engines, rootGui)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _rootGui = rootGui,
                _passBillboard = nil,
                _passLabel = nil,
                _tackleRing = nil,
                _gkBanner = nil,
                _gkBannerText = nil,
            }, WorldIndicators)
            self:_initVisuals()
            return self
        end

        function WorldIndicators:_initVisuals()
            local bb = Instance.new("BillboardGui")
            bb.Name = "LouisHub_PassMarker"
            bb.Size = UDim2.fromOffset(116, 28)
            bb.StudsOffset = Vector3.new(0, 4.4, 0)
            bb.AlwaysOnTop = true
            bb.Enabled = false
            bb.Parent = self._rootGui

            local pill = Instance.new("Frame")
            pill.Size = UDim2.fromScale(1, 1)
            pill.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
            pill.BackgroundTransparency = 0.2
            pill.Parent = bb

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = pill

            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(70, 235, 160)
            stroke.Thickness = 1.5
            stroke.Parent = pill

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.fromScale(1, 1)
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.GothamBold
            lbl.TextSize = 11
            lbl.TextColor3 = Color3.fromRGB(220, 255, 240)
            lbl.Text = "PASS"
            lbl.Parent = pill

            self._passBillboard = bb
            self._passLabel = lbl
            self._janitor:Add(bb, "Destroy")

            local ring = Instance.new("Part")
            ring.Name = "LouisHub_TackleRing"
            ring.Shape = Enum.PartType.Cylinder
            ring.Material = Enum.Material.Neon
            ring.Color = Color3.fromRGB(64, 196, 255)
            ring.Transparency = 1
            ring.Anchored = true
            ring.CanCollide = false
            ring.CanQuery = false
            ring.CanTouch = false
            ring.CastShadow = false
            ring.Parent = workspace.CurrentCamera or workspace
            self._tackleRing = ring
            self._janitor:Add(ring, "Destroy")

            local gkBanner = Instance.new("Frame")
            gkBanner.Name = "LouisHub_GKAdvisor"
            gkBanner.AnchorPoint = Vector2.new(0.5, 0)
            gkBanner.Position = UDim2.new(0.5, 0, 0.16, 0)
            gkBanner.Size = UDim2.fromOffset(310, 32)
            gkBanner.BackgroundColor3 = Color3.fromRGB(22, 16, 20)
            gkBanner.BackgroundTransparency = 0.16
            gkBanner.Visible = false
            gkBanner.Parent = self._rootGui

            local gkCorner = Instance.new("UICorner")
            gkCorner.CornerRadius = UDim.new(0, 8)
            gkCorner.Parent = gkBanner

            local gkStroke = Instance.new("UIStroke")
            gkStroke.Color = Color3.fromRGB(255, 110, 90)
            gkStroke.Thickness = 1.4
            gkStroke.Parent = gkBanner

            local gkTxt = Instance.new("TextLabel")
            gkTxt.Size = UDim2.fromScale(1, 1)
            gkTxt.BackgroundTransparency = 1
            gkTxt.Font = Enum.Font.GothamBold
            gkTxt.TextSize = 11
            gkTxt.TextColor3 = Color3.fromRGB(255, 235, 235)
            gkTxt.Text = ""
            gkTxt.Parent = gkBanner

            self._gkBanner = gkBanner
            self._gkBannerText = gkTxt
            self._janitor:Add(gkBanner, "Destroy")
        end

        function WorldIndicators:Render()
            local isGk = self._match:IsGoalkeeper()
            local root = self._player:GetRoot()

            if not isGk and self._store:Get("Striker.PassLaneRadar") and self._ball:IsLocalOwner() then
                local candidates = self._engines.PassLane:GetLastCandidates()
                local best = candidates and candidates[1]
                if best and best.Character and best.Character.Parent then
                    local targetRoot = best.Character:FindFirstChild("HumanoidRootPart")
                    if targetRoot then
                        self._passBillboard.Adornee = targetRoot
                        self._passLabel.Text = string.format("%s • %.0fst", best.RecommendedPassType == "LobPass" and "LOB" or "PASS", best.Distance)
                        self._passBillboard.Enabled = true
                    else
                        self._passBillboard.Enabled = false
                    end
                else
                    self._passBillboard.Enabled = false
                end
            else
                self._passBillboard.Enabled = false
            end

            local cam = workspace.CurrentCamera
            if cam and self._tackleRing.Parent ~= cam then
                self._tackleRing.Parent = cam
            end
            if not isGk and root and self._store:Get("Striker.TackleReachRing") and not self._ball:IsLocalOwner() then
                local _, maxR = self._engines.Tackle:GetReachLimits()
                local ballPos = self._ball:GetPosition()
                local inRange = ballPos and ((ballPos - root.Position) * Vector3.new(1, 0, 1)).Magnitude <= maxR
                self._tackleRing.Size = Vector3.new(0.08, maxR * 2, maxR * 2)
                self._tackleRing.CFrame = CFrame.new(root.Position.X, root.Position.Y - 2.6, root.Position.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
                self._tackleRing.Color = inRange and Color3.fromRGB(70, 255, 150) or Color3.fromRGB(64, 196, 255)
                self._tackleRing.Transparency = inRange and 0.68 or 0.86
            else
                self._tackleRing.Transparency = 1
            end

            if isGk and self._store:Get("Goalkeeper.DiveAdvisor") then
                local analysis = self._engines.Goalkeeper:GetLastAnalysis()
                local dmcInfo = self._engines.DmcGK:GetTelemetryInfo()
                if analysis and analysis.IncomingThreat and analysis.DiveAdvice then
                    local adv = analysis.DiveAdvice
                    local tag = adv.NeedsJump and "JUMP" or ("DIVE " .. tostring(adv.DirectionName))
                    local assistTag = adv.AssistActive and "ASSIST LOCK" or "3D SWEPT"
                    self._gkBannerText.Text = string.format("INBOUND %.2fs  |  %s  |  %s",
                        adv.OffsetSeconds or analysis.IncomingThreat.ETA,
                        tag,
                        assistTag
                    )
                    self._gkBanner.Visible = true
                elseif analysis and analysis.PreShotThreat and self._store:Get("Goalkeeper.PreShotThreatAlert") then
                    self._gkBannerText.Text = string.format("CHARGING SHOT  |  ETA %.2fs  |  %.0f st/s",
                        analysis.PreShotThreat.ETA,
                        analysis.PreShotThreat.ShotSpeed
                    )
                    self._gkBanner.Visible = true
                elseif dmcInfo and (dmcInfo.DisplayStatus == "CLOSE-RANGE RUSH" or dmcInfo.DisplayStatus == "COVERING ANGLE" or dmcInfo.DisplayStatus == "CATCH OBSERVED") then
                    self._gkBannerText.Text = string.format("DMC GK  |  %s", tostring(dmcInfo.DisplayStatus))
                    self._gkBanner.Visible = true
                else
                    self._gkBanner.Visible = false
                end
            else
                self._gkBanner.Visible = false
            end
        end

        function WorldIndicators:Destroy()
            self._janitor:Destroy()
        end

        return WorldIndicators
    end)

    --========================================================================
    -- MODULE: Visuals/PitchRadar2D (Mobile-Scaled Tactical Minimap)
    --========================================================================
    LouisHub.Define("Visuals/PitchRadar2D", function(Require)
        local Janitor = Require("Core/Janitor")

        local PitchRadar2D = {}
        PitchRadar2D.__index = PitchRadar2D

        local MAX_PLAYER_DOTS = 24
        local MAX_BARRICADES = 12

        function PitchRadar2D.new(store, locale, matchBridge, ballBridge, playerBridge, engines, rootGui)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _store = store,
                _locale = locale,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _rootGui = rootGui,
                _container = nil,
                _uiScale = nil,
                _titleLabel = nil,
                _pitchArea = nil,
                _dots = {},
                _barricades = {},
                _localDot = nil,
                _ballDot = nil,
                _landingDot = nil,
            }, PitchRadar2D)
            self:_buildUI()
            return self
        end

        function PitchRadar2D:_updateScale()
            if not self._uiScale then
                return
            end
            local cam = workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local autoFit = (vp.Y < 480) and math.clamp(vp.Y / 480, 0.65, 1.0) or 1.0
            self._uiScale.Scale = autoFit
        end

        function PitchRadar2D:_buildUI()
            local size = self._store:Get("Visuals.RadarSize") or 156
            local savedPos = self._store:Get("UI.RadarPos")
            local frame = Instance.new("Frame")
            frame.Name = "LouisHub_PitchRadar"
            if type(savedPos) == "table" then
                frame.Position = UDim2.new(savedPos.XS or 0, savedPos.XO or 14, savedPos.YS or 0.5, savedPos.YO or -105)
            else
                frame.Position = UDim2.new(0, 14, 0.5, -size * 0.65)
            end
            frame.Size = UDim2.fromOffset(size, math.floor(size * 1.35))
            frame.BackgroundColor3 = Color3.fromRGB(12, 16, 22)
            frame.BackgroundTransparency = 0.18
            frame.Parent = self._rootGui

            local uiScale = Instance.new("UIScale")
            uiScale.Parent = frame
            self._uiScale = uiScale

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 10)
            corner.Parent = frame

            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(55, 72, 95)
            stroke.Thickness = 1.2
            stroke.Parent = frame

            local title = Instance.new("TextLabel")
            title.Size = UDim2.new(1, 0, 0, 18)
            title.BackgroundTransparency = 1
            title.Font = Enum.Font.GothamBold
            title.TextSize = 10
            title.TextColor3 = Color3.fromRGB(165, 200, 235)
            title.Text = self._locale and self._locale:T("RADAR_TITLE") or "LOUIS HUB RADAR"
            title.Parent = frame
            self._titleLabel = title

            self._janitor:Add(self._store:OnChanged("Meta.Language", function()
                if self._titleLabel and self._locale then
                    self._titleLabel.Text = self._locale:T("RADAR_TITLE")
                end
            end))

            local pitch = Instance.new("Frame")
            pitch.Name = "Pitch"
            pitch.Position = UDim2.fromOffset(8, 20)
            pitch.Size = UDim2.new(1, -16, 1, -28)
            pitch.BackgroundColor3 = Color3.fromRGB(18, 34, 28)
            pitch.BackgroundTransparency = 0.3
            pitch.ClipsDescendants = true
            pitch.Parent = frame

            local pitchStroke = Instance.new("UIStroke")
            pitchStroke.Color = Color3.fromRGB(70, 120, 95)
            pitchStroke.Thickness = 1
            pitchStroke.Parent = pitch

            local halfLine = Instance.new("Frame")
            halfLine.AnchorPoint = Vector2.new(0, 0.5)
            halfLine.Position = UDim2.fromScale(0, 0.5)
            halfLine.Size = UDim2.new(1, 0, 0, 1)
            halfLine.BackgroundColor3 = Color3.fromRGB(80, 135, 105)
            halfLine.BorderSizePixel = 0
            halfLine.Parent = pitch

            local function makeDot(dotName, pxSize, color, zIdx)
                local d = Instance.new("Frame")
                d.Name = dotName
                d.AnchorPoint = Vector2.new(0.5, 0.5)
                d.Size = UDim2.fromOffset(pxSize, pxSize)
                d.BackgroundColor3 = color
                d.BorderSizePixel = 0
                d.Visible = false
                d.ZIndex = zIdx or 2
                d.Parent = pitch
                local c = Instance.new("UICorner")
                c.CornerRadius = UDim.new(1, 0)
                c.Parent = d
                return d
            end

            for i = 1, MAX_PLAYER_DOTS do
                self._dots[i] = makeDot("Actor_" .. i, 7, Color3.fromRGB(255, 90, 90), 3)
            end
            for i = 1, MAX_BARRICADES do
                local b = Instance.new("Frame")
                b.AnchorPoint = Vector2.new(0.5, 0.5)
                b.Size = UDim2.fromOffset(10, 4)
                b.BackgroundColor3 = Color3.fromRGB(255, 160, 50)
                b.BorderSizePixel = 0
                b.Visible = false
                b.ZIndex = 2
                b.Parent = pitch
                self._barricades[i] = b
            end

            self._localDot = makeDot("Local", 9, Color3.fromRGB(64, 225, 255), 5)
            self._ballDot = makeDot("Ball", 8, Color3.fromRGB(255, 235, 70), 6)
            self._landingDot = makeDot("Landing", 6, Color3.fromRGB(90, 255, 150), 4)

            local dragging = false
            local dragInput, dragStart, startPos
            self._janitor:Connect(frame.InputBegan, function(input)
                if self._store:Get("UI.HudLocked") then
                    return
                end
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    dragging = true
                    dragInput = input
                    dragStart = input.Position
                    startPos = frame.Position
                end
            end)
            self._janitor:Connect(UserInputService.InputChanged, function(input)
                if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
                    local delta = input.Position - dragStart
                    frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
                end
            end)
            self._janitor:Connect(UserInputService.InputEnded, function(input)
                if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    dragging = false
                    dragInput = nil
                    local p = frame.Position
                    self._store:Set("UI.RadarPos", {
                        XS = p.X.Scale,
                        XO = p.X.Offset,
                        YS = p.Y.Scale,
                        YO = p.Y.Offset,
                    })
                end
            end)

            self._container = frame
            self._pitchArea = pitch
            self._janitor:Add(frame, "Destroy")
            self:_updateScale()
        end

        function PitchRadar2D:_getPitchTransform()
            local map = workspace:FindFirstChild("Map")
            local data = map and map:FindFirstChild("Data")
            local t1Goal = data and data:FindFirstChild("Team1") and data.Team1:FindFirstChild("Goal")
            local t2Goal = data and data:FindFirstChild("Team2") and data.Team2:FindFirstChild("Goal")

            if t1Goal and t2Goal then
                local p1 = t1Goal.Position
                local p2 = t2Goal.Position
                local center = (p1 + p2) * 0.5
                local axisZ = Vector3.new(p2.X - p1.X, 0, p2.Z - p1.Z)
                local halfLen = math.max(80, axisZ.Magnitude * 0.52)
                local fwd = axisZ.Magnitude > 1e-4 and axisZ.Unit or Vector3.new(0, 0, 1)
                local right = Vector3.new(-fwd.Z, 0, fwd.X)
                local myTeam = self._match:GetLocalTeamName()
                if myTeam == "Team2" then
                    fwd = -fwd
                    right = -right
                end
                return center, right, fwd, halfLen * 0.72, halfLen
            end

            return Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), 130, 190
        end

        function PitchRadar2D:_project(worldPos, center, right, fwd, halfW, halfL)
            local rel = Vector3.new(worldPos.X - center.X, 0, worldPos.Z - center.Z)
            local nx = math.clamp(0.5 + (rel:Dot(right) / (halfW * 2)), 0.03, 0.97)
            local ny = math.clamp(0.5 - (rel:Dot(fwd) / (halfL * 2)), 0.03, 0.97)
            return UDim2.fromScale(nx, ny)
        end

        function PitchRadar2D:Render(actorsSnapshot)
            local enabled = self._store:Get("Visuals.Radar2DEnabled") == true
            self._container.Visible = enabled
            if not enabled then
                return
            end

            self:_updateScale()
            local size = self._store:Get("Visuals.RadarSize") or 156
            self._container.Size = UDim2.fromOffset(size, math.floor(size * 1.35))
            self._container.BackgroundTransparency = 1 - math.clamp(self._store:Get("Visuals.RadarOpacity") or 0.85, 0.2, 1)

            local center, right, fwd, halfW, halfL = self:_getPitchTransform()

            for i = 1, MAX_PLAYER_DOTS do
                self._dots[i].Visible = false
            end
            for i = 1, MAX_BARRICADES do
                self._barricades[i].Visible = false
            end

            local dotIdx = 0
            if actorsSnapshot then
                for _, mate in ipairs(actorsSnapshot.Teammates or {}) do
                    dotIdx = dotIdx + 1
                    if dotIdx <= MAX_PLAYER_DOTS then
                        local d = self._dots[dotIdx]
                        d.Position = self:_project(mate.Position, center, right, fwd, halfW, halfL)
                        d.BackgroundColor3 = mate.IsGoalkeeper and Color3.fromRGB(255, 210, 75) or Color3.fromRGB(70, 210, 255)
                        d.Visible = true
                    end
                end
                for _, enemy in ipairs(actorsSnapshot.Enemies or {}) do
                    dotIdx = dotIdx + 1
                    if dotIdx <= MAX_PLAYER_DOTS then
                        local d = self._dots[dotIdx]
                        d.Position = self:_project(enemy.Position, center, right, fwd, halfW, halfL)
                        d.BackgroundColor3 = enemy.IsSliding and Color3.fromRGB(255, 60, 220)
                            or (enemy.IsGoalkeeper and Color3.fromRGB(255, 165, 50) or Color3.fromRGB(255, 85, 85))
                        d.Visible = true
                    end
                end
            end

            local root = self._player:GetRoot()
            if root then
                self._localDot.Position = self:_project(root.Position, center, right, fwd, halfW, halfL)
                self._localDot.Visible = true
            else
                self._localDot.Visible = false
            end

            local ballSnap = self._ball:GetSnapshot()
            if ballSnap.Position then
                self._ballDot.Position = self:_project(ballSnap.Position, center, right, fwd, halfW, halfL)
                self._ballDot.Visible = true
            else
                self._ballDot.Visible = false
            end

            self._landingDot.Visible = false
            if ballSnap.State and not ballSnap.IsLocalOwner and (ballSnap.Mode == "Airborne" or ballSnap.Mode == "Rolling") then
                local traj = self._engines.Physics:SampleTrajectory(ballSnap.State, ballSnap.BoundaryWorld, 1.5, 0.08, 1)
                if traj and traj.Landing then
                    self._landingDot.Position = self:_project(traj.Landing.Position, center, right, fwd, halfW, halfL)
                    self._landingDot.Visible = true
                end
            end

            local barricades = self._engines.GoalSolver:GetActiveBarricadeParts()
            for i = 1, math.min(#barricades, MAX_BARRICADES) do
                local part = barricades[i]
                if part and part.Parent then
                    local b = self._barricades[i]
                    b.Position = self:_project(part.Position, center, right, fwd, halfW, halfL)
                    b.Visible = true
                end
            end
        end

        function PitchRadar2D:Destroy()
            self._janitor:Destroy()
        end

        return PitchRadar2D
    end)

    --========================================================================
    -- BOOTSTRAP PART 3
    --========================================================================
    local ctx = LouisHub.Context

    local rootGui = createExecutorGui("LouisHub_Root")
    ctx.RootGui = rootGui

    local ActionDispatcherClass = LouisHub.Require("Automation/ActionDispatcher")
    local SprintControllerClass = LouisHub.Require("Automation/SprintController")
    local DmcAutoDribbleClass = LouisHub.Require("Automation/DmcAutoDribble")
    local StrikerControllerClass = LouisHub.Require("Automation/StrikerController")
    local GoalkeeperControllerClass = LouisHub.Require("Automation/GoalkeeperController")
    local TrajectoryOverlay3DClass = LouisHub.Require("Visuals/TrajectoryOverlay3D")
    local WorldIndicatorsClass = LouisHub.Require("Visuals/WorldIndicators")
    local PitchRadar2DClass = LouisHub.Require("Visuals/PitchRadar2D")

    local actionDispatcher = ActionDispatcherClass.new(ctx.Store, ctx.HookGuard, ctx.Player, ctx.Ball, ctx.Match, ctx.Engines)
    local sprintController = SprintControllerClass.new(ctx.Store, ctx.Player, ctx.Match)
    local dmcDribble = DmcAutoDribbleClass.new(ctx.Store, ctx.HookGuard)
    local strikerController = StrikerControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, actionDispatcher, dmcDribble)
    local goalkeeperController = GoalkeeperControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Engines)

    local trajectoryOverlay3D = TrajectoryOverlay3DClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines)
    local worldIndicators = WorldIndicatorsClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)
    local pitchRadar2D = PitchRadar2DClass.new(ctx.Store, ctx.Locale, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)

    ctx.Automation = {
        Dispatcher = actionDispatcher,
        Sprint = sprintController,
        Dribble = dmcDribble,
        Striker = strikerController,
        Goalkeeper = goalkeeperController,
    }

    ctx.Visuals = {
        Trajectory3D = trajectoryOverlay3D,
        Indicators = worldIndicators,
        Radar2D = pitchRadar2D,
    }

    local latestActorsSnapshot = { Teammates = {}, Enemies = {}, EnemyGoalkeeper = nil }

    ctx.Scheduler:AddHeartbeat("LouisHub_Automation", 0, function(dt)
        latestActorsSnapshot = ctx.Player:GetAllActorsSnapshot()
        sprintController:Step()
        goalkeeperController:Step(dt)
        if not ctx.Match:IsGoalkeeper() then
            strikerController:Step(latestActorsSnapshot)
        end
    end)

    ctx.Scheduler:AddRenderStep("LouisHub_Visuals", 0, function()
        trajectoryOverlay3D:Render()
        worldIndicators:Render()
        pitchRadar2D:Render(latestActorsSnapshot)
    end)

    local hotkeyConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        local flickKeyName = ctx.Store:Get("Striker.FlickComboKey") or "F"
        local gkDiveKeyName = ctx.Store:Get("Goalkeeper.SmartDiveKey") or "E"

        local flickKey = Enum.KeyCode[flickKeyName]
        local gkKey = Enum.KeyCode[gkDiveKeyName]

        if flickKey and input.KeyCode == flickKey and not ctx.Match:IsGoalkeeper() then
            strikerController:TriggerFlickCombo()
        elseif gkKey and input.KeyCode == gkKey and ctx.Match:IsGoalkeeper() then
            goalkeeperController:TriggerSmartDive()
        end
    end)

    LouisHub.OnDestroy(function()
        if hotkeyConn and hotkeyConn.Connected then
            hotkeyConn:Disconnect()
        end
        pcall(function() dmcDribble:Destroy() end)
        pcall(function() actionDispatcher:Destroy() end)
        pcall(function() sprintController:Destroy() end)
        pcall(function() trajectoryOverlay3D:Destroy() end)
        pcall(function() worldIndicators:Destroy() end)
        pcall(function() pitchRadar2D:Destroy() end)
        pcall(function()
            if rootGui and rootGui.Parent then
                rootGui:Destroy()
            end
        end)
    end)

    LouisHub.PartLoaded[3] = true
    print(string.format("[LouisHub v%s] Part 3/4 initialized (Dmc Auto-Dribble + Dmc GK Link + Visuals ready)", LouisHub.Version))
end

Bilang "lanjut part 4" untuk Part 4/4 (Bilingual UI Dashboard yang sudah
bersih 100% dari teks mentah LBL_/SEC_/SUB_, semua kontrol GK & Dribble Dmc
terpasang, QuickHud + UI Hit-Test integration, ToastManager, dan Config
Save/Load). Berikut Part 4/4 (Bilingual UI Dashboard lengkap dengan seluruh
kontrol Dmc Goalkeeper & Dmc Auto-Dribble, label UI yang sudah 100% bersih tanpa
awalan LBL_/SEC_/SUB_, QuickHUD adaptif mobile/PC, UI hit-test integration agar
klik menu tidak mengganggu Dmc Auto-Dribble, serta Config JSON Save/Load).

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.2.0
-- PART 4/4: BILINGUAL DASHBOARD, DMC GK/DRIBBLE UI, QUICK HUD & CONFIG
-- Requires Part 1/4, Part 2/4 & Part 3/4 loaded in getgenv().LouisHub
--============================================================================
do
    local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
    local LouisHub = GlobalEnv.LouisHub

    if type(LouisHub) ~= "table"
        or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1] and LouisHub.PartLoaded[2] and LouisHub.PartLoaded[3])
    then
        error("[LouisHub] Parts 1/4, 2/4, and 3/4 must be executed before Part 4/4!", 2)
    end

    local UserInputService = LouisHub.SafeService("UserInputService")
    local TweenService = LouisHub.SafeService("TweenService")

    local function tr(ctx, key, ...)
        if ctx and ctx.Locale and type(ctx.Locale.T) == "function" then
            return ctx.Locale:T(key, ...)
        end
        if select("#", ...) > 0 then
            local ok, res = pcall(string.format, tostring(key), ...)
            if ok then
                return res
            end
        end
        return tostring(key)
    end

    --========================================================================
    -- MODULE: UI/Theme
    --========================================================================
    LouisHub.Define("UI/Theme", function()
        return {
            Colors = {
                BgMain = Color3.fromRGB(13, 17, 24),
                BgCard = Color3.fromRGB(20, 26, 36),
                BgControl = Color3.fromRGB(28, 36, 49),
                BgHover = Color3.fromRGB(36, 46, 62),
                BgDanger = Color3.fromRGB(46, 16, 22),
                Stroke = Color3.fromRGB(52, 66, 88),
                Accent = Color3.fromRGB(64, 196, 255),
                AccentDark = Color3.fromRGB(26, 86, 120),
                Success = Color3.fromRGB(72, 232, 148),
                Warning = Color3.fromRGB(255, 196, 68),
                Danger = Color3.fromRGB(255, 88, 96),
                TextPrimary = Color3.fromRGB(238, 244, 252),
                TextMuted = Color3.fromRGB(145, 162, 186),
            },
            Fonts = {
                Bold = Enum.Font.GothamBold,
                Medium = Enum.Font.GothamMedium,
                Regular = Enum.Font.Gotham,
            },
        }
    end)

    --========================================================================
    -- MODULE: UI/Components (Clean Bilingual Live-Updating Controls)
    --========================================================================
    LouisHub.Define("UI/Components", function(Require)
        local Theme = Require("UI/Theme")
        local C = Theme.Colors
        local F = Theme.Fonts

        local Components = {}

        function Components.Round(inst, radius)
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(0, radius or 8)
            c.Parent = inst
            return c
        end

        function Components.Stroke(inst, color, thickness, transparency)
            local s = Instance.new("UIStroke")
            s.Color = color or C.Stroke
            s.Thickness = thickness or 1
            s.Transparency = transparency or 0
            s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            s.Parent = inst
            return s
        end

        function Components.Tween(inst, duration, props)
            if not TweenService then
                for k, v in pairs(props) do
                    inst[k] = v
                end
                return nil
            end
            local info = TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            local tw = TweenService:Create(inst, info, props)
            tw:Play()
            return tw
        end

        function Components.BindLocaleText(inst, store, janitor, locale, key, transformFn)
            local function apply()
                local txt = (locale and locale:T(key)) or tostring(key)
                if transformFn then
                    txt = transformFn(txt)
                end
                inst.Text = txt
            end
            apply()
            janitor:Add(store:OnChanged("Meta.Language", apply))
        end

        function Components.MakeDraggable(dragHandle, moveTarget, janitor, isLockedFn, onMoved, onTapped, onDragStateChanged)
            local dragging = false
            local moved = false
            local dragInput = nil
            local dragStart = nil
            local startPos = nil

            janitor:Connect(dragHandle.InputBegan, function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    dragging = true
                    moved = false
                    dragInput = input
                    dragStart = input.Position
                    startPos = moveTarget.Position
                    if onDragStateChanged then
                        onDragStateChanged(true)
                    end
                end
            end)

            janitor:Connect(UserInputService.InputChanged, function(input)
                if not dragging then
                    return
                end
                if input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
                    local delta = input.Position - dragStart
                    if delta.Magnitude > 6 then
                        moved = true
                    end
                    if isLockedFn and isLockedFn() then
                        return
                    end
                    if moved then
                        moveTarget.Position = UDim2.new(
                            startPos.X.Scale,
                            startPos.X.Offset + delta.X,
                            startPos.Y.Scale,
                            startPos.Y.Offset + delta.Y
                        )
                    end
                end
            end)

            janitor:Connect(UserInputService.InputEnded, function(input)
                if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    dragging = false
                    dragInput = nil
                    if onDragStateChanged then
                        onDragStateChanged(false)
                    end
                    if not moved then
                        if onTapped then
                            onTapped()
                        end
                    elseif onMoved and not (isLockedFn and isLockedFn()) then
                        onMoved(moveTarget.Position)
                    end
                end
            end)
        end

        function Components.SectionHeader(parent, store, janitor, locale, titleKey, order)
            local lbl = Instance.new("TextLabel")
            lbl.Name = "Section_" .. tostring(titleKey)
            lbl.LayoutOrder = order
            lbl.Size = UDim2.new(1, 0, 0, 22)
            lbl.BackgroundTransparency = 1
            lbl.Font = F.Bold
            lbl.TextSize = 11
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.TextColor3 = C.Accent
            lbl.Parent = parent
            Components.BindLocaleText(lbl, store, janitor, locale, titleKey, string.upper)
            return lbl
        end

        function Components.WarningBanner(parent, store, janitor, locale, titleKey, bodyKey, watchPath, order)
            local box = Instance.new("Frame")
            box.Name = "WarningBanner"
            box.LayoutOrder = order
            box.Size = UDim2.new(1, 0, 0, 68)
            box.BackgroundColor3 = C.BgDanger
            box.BorderSizePixel = 0
            box.Parent = parent
            Components.Round(box, 8)
            local stroke = Components.Stroke(box, C.Danger, 1.4, 0.15)

            local title = Instance.new("TextLabel")
            title.Position = UDim2.fromOffset(10, 5)
            title.Size = UDim2.new(1, -20, 0, 16)
            title.BackgroundTransparency = 1
            title.Font = F.Bold
            title.TextSize = 11
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextColor3 = C.Danger
            title.Parent = box
            Components.BindLocaleText(title, store, janitor, locale, titleKey)

            local body = Instance.new("TextLabel")
            body.Position = UDim2.fromOffset(10, 22)
            body.Size = UDim2.new(1, -20, 1, -26)
            body.BackgroundTransparency = 1
            body.Font = F.Regular
            body.TextSize = 10
            body.TextXAlignment = Enum.TextXAlignment.Left
            body.TextYAlignment = Enum.TextYAlignment.Top
            body.TextWrapped = true
            body.TextColor3 = C.TextPrimary
            body.Parent = box
            Components.BindLocaleText(body, store, janitor, locale, bodyKey)

            if watchPath then
                local function refreshActive(val)
                    local active = val == true
                    stroke.Thickness = active and 2.0 or 1.2
                    stroke.Transparency = active and 0 or 0.35
                    box.BackgroundColor3 = active and Color3.fromRGB(64, 18, 24) or C.BgDanger
                end
                refreshActive(store:Get(watchPath))
                janitor:Add(store:OnChanged(watchPath, refreshActive))
            end

            return box
        end

        function Components.Toggle(parent, store, janitor, locale, labelKey, configPath, order, subtitleKey, dangerAccent)
            local hasSub = subtitleKey ~= nil
            local row = Instance.new("Frame")
            row.Name = "Toggle_" .. configPath
            row.LayoutOrder = order
            row.Size = UDim2.new(1, 0, 0, hasSub and 48 or 36)
            row.BackgroundColor3 = C.BgCard
            row.BorderSizePixel = 0
            row.Parent = parent
            Components.Round(row, 8)
            local rowStroke = Components.Stroke(row, dangerAccent and C.Danger or C.Stroke, 1, dangerAccent and 0.25 or 0.35)

            local title = Instance.new("TextLabel")
            title.Position = UDim2.fromOffset(12, hasSub and 5 or 0)
            title.Size = UDim2.new(1, -70, 0, hasSub and 18 or 36)
            title.BackgroundTransparency = 1
            title.Font = F.Medium
            title.TextSize = 12
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextColor3 = dangerAccent and C.Danger or C.TextPrimary
            title.Parent = row
            Components.BindLocaleText(title, store, janitor, locale, labelKey)

            if hasSub then
                local sub = Instance.new("TextLabel")
                sub.Position = UDim2.fromOffset(12, 23)
                sub.Size = UDim2.new(1, -70, 0, 20)
                sub.BackgroundTransparency = 1
                sub.Font = F.Regular
                sub.TextSize = 10
                sub.TextWrapped = true
                sub.TextXAlignment = Enum.TextXAlignment.Left
                sub.TextColor3 = C.TextMuted
                sub.Parent = row
                Components.BindLocaleText(sub, store, janitor, locale, subtitleKey)
            end

            local switch = Instance.new("TextButton")
            switch.AnchorPoint = Vector2.new(1, 0.5)
            switch.Position = UDim2.new(1, -10, 0.5, 0)
            switch.Size = UDim2.fromOffset(42, 22)
            switch.AutoButtonColor = false
            switch.Text = ""
            switch.BackgroundColor3 = C.BgControl
            switch.Parent = row
            Components.Round(switch, 11)

            local knob = Instance.new("Frame")
            knob.AnchorPoint = Vector2.new(0, 0.5)
            knob.Position = UDim2.new(0, 3, 0.5, 0)
            knob.Size = UDim2.fromOffset(16, 16)
            knob.BackgroundColor3 = C.TextMuted
            knob.BorderSizePixel = 0
            knob.Parent = switch
            Components.Round(knob, 8)

            local onTrackCol = dangerAccent and Color3.fromRGB(115, 28, 36) or C.AccentDark
            local onKnobCol = dangerAccent and C.Danger or C.Accent

            local function refresh(val)
                local on = val == true
                Components.Tween(switch, 0.14, {
                    BackgroundColor3 = on and onTrackCol or C.BgControl,
                })
                Components.Tween(knob, 0.14, {
                    Position = on and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
                    BackgroundColor3 = on and onKnobCol or C.TextMuted,
                })
                if dangerAccent then
                    rowStroke.Transparency = on and 0 or 0.35
                end
            end

            refresh(store:Get(configPath))
            janitor:Add(store:OnChanged(configPath, refresh))

            janitor:Connect(switch.MouseButton1Click, function()
                store:Set(configPath, not (store:Get(configPath) == true))
            end)

            return row
        end

        function Components.Slider(parent, store, janitor, locale, scrollFrame, labelKey, configPath, minVal, maxVal, stepVal, suffix, order, onSlidingChanged)
            local row = Instance.new("Frame")
            row.Name = "Slider_" .. configPath
            row.LayoutOrder = order
            row.Size = UDim2.new(1, 0, 0, 50)
            row.BackgroundColor3 = C.BgCard
            row.BorderSizePixel = 0
            row.Parent = parent
            Components.Round(row, 8)
            Components.Stroke(row, C.Stroke, 1, 0.35)

            local title = Instance.new("TextLabel")
            title.Position = UDim2.fromOffset(12, 5)
            title.Size = UDim2.new(0.65, -12, 0, 18)
            title.BackgroundTransparency = 1
            title.Font = F.Medium
            title.TextSize = 12
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextColor3 = C.TextPrimary
            title.Parent = row
            Components.BindLocaleText(title, store, janitor, locale, labelKey)

            local valueLbl = Instance.new("TextLabel")
            valueLbl.AnchorPoint = Vector2.new(1, 0)
            valueLbl.Position = UDim2.new(1, -12, 0, 5)
            valueLbl.Size = UDim2.new(0.35, -12, 0, 18)
            valueLbl.BackgroundTransparency = 1
            valueLbl.Font = F.Bold
            valueLbl.TextSize = 11
            valueLbl.TextXAlignment = Enum.TextXAlignment.Right
            valueLbl.TextColor3 = C.Accent
            valueLbl.Text = ""
            valueLbl.Parent = row

            local track = Instance.new("Frame")
            track.Position = UDim2.new(0, 12, 0, 31)
            track.Size = UDim2.new(1, -24, 0, 8)
            track.BackgroundColor3 = C.BgControl
            track.BorderSizePixel = 0
            track.Parent = row
            Components.Round(track, 4)

            local fill = Instance.new("Frame")
            fill.Size = UDim2.fromScale(0.5, 1)
            fill.BackgroundColor3 = C.Accent
            fill.BorderSizePixel = 0
            fill.Parent = track
            Components.Round(fill, 4)

            local thumb = Instance.new("Frame")
            thumb.AnchorPoint = Vector2.new(0.5, 0.5)
            thumb.Position = UDim2.fromScale(0.5, 0.5)
            thumb.Size = UDim2.fromOffset(14, 14)
            thumb.BackgroundColor3 = C.TextPrimary
            thumb.BorderSizePixel = 0
            thumb.Parent = track
            Components.Round(thumb, 7)

            local step = stepVal or 1
            local function formatNum(n)
                if step < 1 then
                    return string.format("%.2f%s", n, suffix or "")
                end
                return string.format("%d%s", math.round(n), suffix or "")
            end

            local function refresh(val)
                local num = tonumber(val) or minVal
                num = math.clamp(num, minVal, maxVal)
                local alpha = (maxVal > minVal) and ((num - minVal) / (maxVal - minVal)) or 0
                fill.Size = UDim2.fromScale(alpha, 1)
                thumb.Position = UDim2.fromScale(alpha, 0.5)
                valueLbl.Text = formatNum(num)
            end

            local function applyFromInputX(screenX)
                local absPos = track.AbsolutePosition.X
                local absSize = math.max(1, track.AbsoluteSize.X)
                local alpha = math.clamp((screenX - absPos) / absSize, 0, 1)
                local raw = minVal + (maxVal - minVal) * alpha
                local snapped = math.round(raw / step) * step
                snapped = math.clamp(snapped, minVal, maxVal)
                if step >= 1 then
                    snapped = math.round(snapped)
                else
                    snapped = math.round(snapped * 100) / 100
                end
                store:Set(configPath, snapped)
            end

            local sliding = false
            local activeInput = nil

            local hitZone = Instance.new("TextButton")
            hitZone.BackgroundTransparency = 1
            hitZone.Text = ""
            hitZone.Position = UDim2.new(0, 0, 0, -8)
            hitZone.Size = UDim2.new(1, 0, 1, 16)
            hitZone.Parent = track

            janitor:Connect(hitZone.InputBegan, function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    sliding = true
                    activeInput = input
                    if scrollFrame then
                        scrollFrame.ScrollingEnabled = false
                    end
                    if onSlidingChanged then
                        onSlidingChanged(true)
                    end
                    applyFromInputX(input.Position.X)
                end
            end)

            janitor:Connect(UserInputService.InputChanged, function(input)
                if not sliding then
                    return
                end
                if input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement then
                    applyFromInputX(input.Position.X)
                end
            end)

            janitor:Connect(UserInputService.InputEnded, function(input)
                if sliding and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                    sliding = false
                    activeInput = nil
                    if scrollFrame then
                        scrollFrame.ScrollingEnabled = true
                    end
                    if onSlidingChanged then
                        onSlidingChanged(false)
                    end
                end
            end)

            refresh(store:Get(configPath))
            janitor:Add(store:OnChanged(configPath, refresh))
            return row
        end

        function Components.Selector(parent, store, janitor, locale, labelKey, configPath, options, order, displayMap)
            local row = Instance.new("Frame")
            row.Name = "Selector_" .. configPath
            row.LayoutOrder = order
            row.Size = UDim2.new(1, 0, 0, 36)
            row.BackgroundColor3 = C.BgCard
            row.BorderSizePixel = 0
            row.Parent = parent
            Components.Round(row, 8)
            Components.Stroke(row, C.Stroke, 1, 0.35)

            local title = Instance.new("TextLabel")
            title.Position = UDim2.fromOffset(12, 0)
            title.Size = UDim2.new(0.48, -12, 1, 0)
            title.BackgroundTransparency = 1
            title.Font = F.Medium
            title.TextSize = 12
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextColor3 = C.TextPrimary
            title.Parent = row
            Components.BindLocaleText(title, store, janitor, locale, labelKey)

            local btn = Instance.new("TextButton")
            btn.AnchorPoint = Vector2.new(1, 0.5)
            btn.Position = UDim2.new(1, -10, 0.5, 0)
            btn.Size = UDim2.new(0.48, 0, 0, 24)
            btn.BackgroundColor3 = C.BgControl
            btn.AutoButtonColor = false
            btn.Font = F.Bold
            btn.TextSize = 11
            btn.TextColor3 = C.Accent
            btn.Text = ""
            btn.Parent = row
            Components.Round(btn, 6)
            Components.Stroke(btn, C.Stroke, 1, 0.2)

            local function refresh(val)
                local raw = val or options[1]
                local shown = (displayMap and displayMap[raw]) or raw
                btn.Text = "< " .. tostring(shown) .. " >"
            end

            refresh(store:Get(configPath))
            janitor:Add(store:OnChanged(configPath, refresh))

            janitor:Connect(btn.MouseButton1Click, function()
                local cur = store:Get(configPath)
                local curIdx = 1
                for i, opt in ipairs(options) do
                    if opt == cur then
                        curIdx = i
                        break
                    end
                end
                local nextIdx = (curIdx % #options) + 1
                store:Set(configPath, options[nextIdx])
            end)

            return row
        end

        function Components.Keybind(parent, store, janitor, locale, labelKey, configPath, order)
            local row = Instance.new("Frame")
            row.Name = "Keybind_" .. configPath
            row.LayoutOrder = order
            row.Size = UDim2.new(1, 0, 0, 36)
            row.BackgroundColor3 = C.BgCard
            row.BorderSizePixel = 0
            row.Parent = parent
            Components.Round(row, 8)
            Components.Stroke(row, C.Stroke, 1, 0.35)

            local title = Instance.new("TextLabel")
            title.Position = UDim2.fromOffset(12, 0)
            title.Size = UDim2.new(0.55, -12, 1, 0)
            title.BackgroundTransparency = 1
            title.Font = F.Medium
            title.TextSize = 12
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextColor3 = C.TextPrimary
            title.Parent = row
            Components.BindLocaleText(title, store, janitor, locale, labelKey)

            local btn = Instance.new("TextButton")
            btn.AnchorPoint = Vector2.new(1, 0.5)
            btn.Position = UDim2.new(1, -10, 0.5, 0)
            btn.Size = UDim2.fromOffset(110, 24)
            btn.BackgroundColor3 = C.BgControl
            btn.AutoButtonColor = false
            btn.Font = F.Bold
            btn.TextSize = 11
            btn.TextColor3 = C.TextPrimary
            btn.Text = tostring(store:Get(configPath) or "None")
            btn.Parent = row
            Components.Round(btn, 6)
            Components.Stroke(btn, C.Stroke, 1, 0.2)

            local listening = false
            local function refresh(val)
                if not listening then
                    btn.Text = tostring(val or "None")
                    btn.TextColor3 = C.TextPrimary
                end
            end

            janitor:Add(store:OnChanged(configPath, refresh))

            janitor:Connect(btn.MouseButton1Click, function()
                if listening then
                    return
                end
                listening = true
                btn.Text = (locale and locale:T("PRESS_KEY")) or "Press Key..."
                btn.TextColor3 = C.Warning

                local capConn
                capConn = UserInputService.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
                        listening = false
                        capConn:Disconnect()
                        if input.KeyCode == Enum.KeyCode.Escape then
                            refresh(store:Get(configPath))
                            return
                        end
                        store:Set(configPath, input.KeyCode.Name)
                        refresh(input.KeyCode.Name)
                    end
                end)
                janitor:Add(capConn, "Disconnect")
            end)

            return row
        end

        function Components.Button(parent, store, janitor, locale, textKey, bgColor, textColor, order, onClick)
            local btn = Instance.new("TextButton")
            btn.Name = "Btn_" .. tostring(textKey)
            btn.LayoutOrder = order
            btn.Size = UDim2.new(1, 0, 0, 34)
            btn.BackgroundColor3 = bgColor or C.BgControl
            btn.AutoButtonColor = false
            btn.Font = F.Bold
            btn.TextSize = 12
            btn.TextColor3 = textColor or C.TextPrimary
            btn.Parent = parent
            Components.Round(btn, 8)
            Components.Stroke(btn, C.Stroke, 1, 0.25)
            Components.BindLocaleText(btn, store, janitor, locale, textKey)

            janitor:Connect(btn.MouseButton1Click, function()
                Components.Tween(btn, 0.08, { BackgroundTransparency = 0.25 })
                task.delay(0.08, function()
                    if btn and btn.Parent then
                        Components.Tween(btn, 0.12, { BackgroundTransparency = 0 })
                    end
                end)
                if onClick then
                    onClick()
                end
            end)

            return btn
        end

        return Components
    end)

    --========================================================================
    -- MODULE: UI/ToastManager (Mobile-Safe Top-Right Stack)
    --========================================================================
    LouisHub.Define("UI/ToastManager", function(Require)
        local Janitor = Require("Core/Janitor")
        local Theme = Require("UI/Theme")
        local Components = Require("UI/Components")

        local C = Theme.Colors
        local F = Theme.Fonts

        local ToastManager = {}
        ToastManager.__index = ToastManager

        function ToastManager.new(rootGui)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _container = nil,
            }, ToastManager)

            local container = Instance.new("Frame")
            container.Name = "LouisHub_Toasts"
            container.AnchorPoint = Vector2.new(1, 0)
            container.Position = UDim2.new(1, -14, 0, 48)
            container.Size = UDim2.fromOffset(272, 220)
            container.BackgroundTransparency = 1
            container.ZIndex = 30
            container.Parent = rootGui

            local layout = Instance.new("UIListLayout")
            layout.SortOrder = Enum.SortOrder.LayoutOrder
            layout.VerticalAlignment = Enum.VerticalAlignment.Top
            layout.Padding = UDim.new(0, 6)
            layout.Parent = container

            self._container = container
            self._janitor:Add(container, "Destroy")
            return self
        end

        function ToastManager:Push(message, accentColor, duration)
            if not (self._container and self._container.Parent) then
                return
            end
            local card = Instance.new("Frame")
            card.Size = UDim2.new(1, 0, 0, 36)
            card.BackgroundColor3 = C.BgMain
            card.BackgroundTransparency = 0.06
            card.ZIndex = 31
            card.Parent = self._container
            Components.Round(card, 8)
            Components.Stroke(card, accentColor or C.Accent, 1.4, 0.1)

            local lbl = Instance.new("TextLabel")
            lbl.Position = UDim2.fromOffset(10, 0)
            lbl.Size = UDim2.new(1, -20, 1, 0)
            lbl.BackgroundTransparency = 1
            lbl.Font = F.Medium
            lbl.TextSize = 11
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.TextColor3 = C.TextPrimary
            lbl.TextWrapped = true
            lbl.TextTruncate = Enum.TextTruncate.AtEnd
            lbl.Text = "Louis Hub: " .. tostring(message)
            lbl.ZIndex = 32
            lbl.Parent = card

            task.delay(duration or 2.8, function()
                if card and card.Parent then
                    Components.Tween(card, 0.2, { BackgroundTransparency = 1 })
                    Components.Tween(lbl, 0.2, { TextTransparency = 1 })
                    task.delay(0.22, function()
                        if card and card.Parent then
                            card:Destroy()
                        end
                    end)
                end
            end)
        end

        function ToastManager:Destroy()
            self._janitor:Destroy()
        end

        return ToastManager
    end)

    --========================================================================
    -- MODULE: UI/QuickHud (Adaptive UIScale + Floating Toggle + QuickBar)
    --========================================================================
    LouisHub.Define("UI/QuickHud", function(Require)
        local Janitor = Require("Core/Janitor")
        local Theme = Require("UI/Theme")
        local Components = Require("UI/Components")

        local C = Theme.Colors
        local F = Theme.Fonts

        local QuickHud = {}
        QuickHud.__index = QuickHud

        function QuickHud.new(ctx, rootGui, onToggleDashboard)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _ctx = ctx,
                _rootGui = rootGui,
                _onToggleDashboard = onToggleDashboard,
                _floatBtn = nil,
                _floatStroke = nil,
                _floatStatusDot = nil,
                _floatScale = nil,
                _telemetryPill = nil,
                _telemetryLabel = nil,
                _telemetryScale = nil,
                _quickBar = nil,
                _quickBarScale = nil,
                _strikerRow = nil,
                _gkRow = nil,
                _strikerToggles = {},
                _gkToggles = {},
            }, QuickHud)
            self:_build()
            return self
        end

        function QuickHud:_savePos(configKey, udim2)
            self._ctx.Store:Set(configKey, {
                XS = udim2.X.Scale,
                XO = udim2.X.Offset,
                YS = udim2.Y.Scale,
                YO = udim2.Y.Offset,
            })
        end

        function QuickHud:_loadPos(configKey, defaultUDim2)
            local p = self._ctx.Store:Get(configKey)
            if type(p) == "table" then
                return UDim2.new(p.XS or 0, p.XO or 0, p.YS or 0, p.YO or 0)
            end
            return defaultUDim2
        end

        function QuickHud:_updateHudScale()
            local cam = workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local scale = 1.0
            if vp.X < 700 or vp.Y < 480 then
                scale = math.clamp(math.min(vp.X / 520, vp.Y / 430), 0.68, 0.95)
            end
            if self._telemetryScale then
                self._telemetryScale.Scale = scale
            end
            if self._quickBarScale then
                self._quickBarScale.Scale = scale
            end
            if self._floatScale then
                self._floatScale.Scale = math.max(0.85, scale)
            end
        end

        function QuickHud:_makeQuickToggle(parent, textKey, configPath, order, registryTable)
            local btn = Instance.new("TextButton")
            btn.Name = "Q_" .. tostring(textKey)
            btn.LayoutOrder = order
            btn.Size = UDim2.fromOffset(78, 28)
            btn.AutoButtonColor = false
            btn.BackgroundColor3 = C.BgMain
            btn.BackgroundTransparency = 0.12
            btn.Font = F.Bold
            btn.TextSize = 10
            btn.TextColor3 = C.TextMuted
            btn.Parent = parent
            Components.Round(btn, 7)
            local stroke = Components.Stroke(btn, C.Stroke, 1.2, 0.2)
            Components.BindLocaleText(btn, self._ctx.Store, self._janitor, self._ctx.Locale, textKey)

            local function refresh(val)
                local on = val == true
                btn.BackgroundColor3 = on and C.AccentDark or C.BgMain
                btn.TextColor3 = on and C.TextPrimary or C.TextMuted
                stroke.Color = on and C.Accent or C.Stroke
            end

            refresh(self._ctx.Store:Get(configPath))
            self._janitor:Add(self._ctx.Store:OnChanged(configPath, refresh))

            self._janitor:Connect(btn.MouseButton1Click, function()
                self._ctx.Store:Set(configPath, not (self._ctx.Store:Get(configPath) == true))
            end)

            registryTable[configPath] = btn
            return btn
        end

        function QuickHud:_makeActionBtn(parent, textKey, accentColor, order, onClick)
            local btn = Instance.new("TextButton")
            btn.Name = "A_" .. tostring(textKey)
            btn.LayoutOrder = order
            btn.Size = UDim2.fromOffset(82, 28)
            btn.AutoButtonColor = false
            btn.BackgroundColor3 = accentColor
            btn.BackgroundTransparency = 0.15
            btn.Font = F.Bold
            btn.TextSize = 10
            btn.TextColor3 = C.TextPrimary
            btn.Parent = parent
            Components.Round(btn, 7)
            Components.Stroke(btn, accentColor, 1.2, 0.1)
            Components.BindLocaleText(btn, self._ctx.Store, self._janitor, self._ctx.Locale, textKey)

            self._janitor:Connect(btn.MouseButton1Click, function()
                if onClick then
                    onClick()
                end
            end)
            return btn
        end

        function QuickHud:_build()
            local store = self._ctx.Store

            -- 0. Persistent Floating Toggle Button
            local floatBtn = Instance.new("TextButton")
            floatBtn.Name = "LouisHub_FloatingToggle"
            floatBtn.Position = self:_loadPos("UI.FloatBtnPos", UDim2.new(0, 18, 0.14, 0))
            floatBtn.Size = UDim2.fromOffset(92, 32)
            floatBtn.BackgroundColor3 = C.BgMain
            floatBtn.BackgroundTransparency = 0.08
            floatBtn.AutoButtonColor = false
            floatBtn.Text = ""
            floatBtn.ZIndex = 20
            floatBtn.Parent = self._rootGui
            Components.Round(floatBtn, 16)
            local floatStroke = Components.Stroke(floatBtn, C.Accent, 1.5, 0.2)

            local fScale = Instance.new("UIScale")
            fScale.Parent = floatBtn
            self._floatScale = fScale

            local dot = Instance.new("Frame")
            dot.AnchorPoint = Vector2.new(0, 0.5)
            dot.Position = UDim2.new(0, 10, 0.5, 0)
            dot.Size = UDim2.fromOffset(8, 8)
            dot.BackgroundColor3 = C.Success
            dot.BorderSizePixel = 0
            dot.ZIndex = 21
            dot.Parent = floatBtn
            Components.Round(dot, 4)

            local floatTxt = Instance.new("TextLabel")
            floatTxt.Position = UDim2.fromOffset(24, 0)
            floatTxt.Size = UDim2.new(1, -28, 1, 0)
            floatTxt.BackgroundTransparency = 1
            floatTxt.Font = F.Bold
            floatTxt.TextSize = 11
            floatTxt.TextXAlignment = Enum.TextXAlignment.Left
            floatTxt.TextColor3 = C.TextPrimary
            floatTxt.Text = "LOUIS"
            floatTxt.ZIndex = 21
            floatTxt.Parent = floatBtn

            Components.MakeDraggable(
                floatBtn,
                floatBtn,
                self._janitor,
                function()
                    return store:Get("UI.HudLocked") == true
                end,
                function(newPos)
                    self:_savePos("UI.FloatBtnPos", newPos)
                end,
                function()
                    self._onToggleDashboard()
                end
            )

            self._floatBtn = floatBtn
            self._floatStroke = floatStroke
            self._floatStatusDot = dot
            self._janitor:Add(floatBtn, "Destroy")

            -- 1. Top Telemetry Pill
            local pill = Instance.new("Frame")
            pill.Name = "LouisHub_TelemetryPill"
            pill.AnchorPoint = Vector2.new(0.5, 0)
            pill.Position = self:_loadPos("UI.TelemetryPos", UDim2.new(0.5, 0, 0, 10))
            pill.Size = UDim2.fromOffset(412, 30)
            pill.BackgroundColor3 = C.BgMain
            pill.BackgroundTransparency = 0.14
            pill.Parent = self._rootGui
            Components.Round(pill, 15)
            Components.Stroke(pill, C.Accent, 1.2, 0.35)

            local tScale = Instance.new("UIScale")
            tScale.Parent = pill
            self._telemetryScale = tScale

            local pillText = Instance.new("TextLabel")
            pillText.Position = UDim2.fromOffset(12, 0)
            pillText.Size = UDim2.new(1, -82, 1, 0)
            pillText.BackgroundTransparency = 1
            pillText.Font = F.Bold
            pillText.TextSize = 11
            pillText.TextXAlignment = Enum.TextXAlignment.Left
            pillText.TextColor3 = C.TextPrimary
            pillText.TextTruncate = Enum.TextTruncate.AtEnd
            pillText.Text = "LOUIS HUB | Loading..."
            pillText.Parent = pill

            local menuBtn = Instance.new("TextButton")
            menuBtn.AnchorPoint = Vector2.new(1, 0.5)
            menuBtn.Position = UDim2.new(1, -5, 0.5, 0)
            menuBtn.Size = UDim2.fromOffset(64, 22)
            menuBtn.BackgroundColor3 = C.AccentDark
            menuBtn.AutoButtonColor = false
            menuBtn.Font = F.Bold
            menuBtn.TextSize = 10
            menuBtn.TextColor3 = C.TextPrimary
            menuBtn.Text = "MENU"
            menuBtn.Parent = pill
            Components.Round(menuBtn, 11)
            Components.Stroke(menuBtn, C.Accent, 1, 0.25)

            self._janitor:Connect(menuBtn.MouseButton1Click, function()
                self._onToggleDashboard()
            end)

            Components.MakeDraggable(
                pill,
                pill,
                self._janitor,
                function()
                    return store:Get("UI.HudLocked") == true
                end,
                function(newPos)
                    self:_savePos("UI.TelemetryPos", newPos)
                end
            )

            self._telemetryPill = pill
            self._telemetryLabel = pillText
            self._janitor:Add(pill, "Destroy")

            -- 2. Bottom Quick Action Bar
            local bar = Instance.new("Frame")
            bar.Name = "LouisHub_QuickBar"
            bar.AnchorPoint = Vector2.new(0.5, 1)
            bar.Position = self:_loadPos("UI.QuickBarPos", UDim2.new(0.5, 0, 1, -76))
            bar.Size = UDim2.fromOffset(426, 36)
            bar.BackgroundColor3 = C.BgMain
            bar.BackgroundTransparency = 0.22
            bar.Parent = self._rootGui
            Components.Round(bar, 10)
            Components.Stroke(bar, C.Stroke, 1.2, 0.25)

            local qScale = Instance.new("UIScale")
            qScale.Parent = bar
            self._quickBarScale = qScale

            Components.MakeDraggable(
                bar,
                bar,
                self._janitor,
                function()
                    return store:Get("UI.HudLocked") == true
                end,
                function(newPos)
                    self:_savePos("UI.QuickBarPos", newPos)
                end
            )

            local function createRoleRow(rowName)
                local r = Instance.new("Frame")
                r.Name = rowName
                r.Size = UDim2.fromScale(1, 1)
                r.BackgroundTransparency = 1
                r.Parent = bar

                local l = Instance.new("UIListLayout")
                l.FillDirection = Enum.FillDirection.Horizontal
                l.HorizontalAlignment = Enum.HorizontalAlignment.Center
                l.VerticalAlignment = Enum.VerticalAlignment.Center
                l.SortOrder = Enum.SortOrder.LayoutOrder
                l.Padding = UDim.new(0, 5)
                l.Parent = r
                return r
            end

            local strikerRow = createRoleRow("StrikerQuickRow")
            self:_makeQuickToggle(strikerRow, "Q_SHOOT", "Striker.AutoShoot", 1, self._strikerToggles)
            self:_makeQuickToggle(strikerRow, "Q_VOLLEY", "Striker.AutoVolley", 2, self._strikerToggles)
            self:_makeQuickToggle(strikerRow, "Q_DRIBBLE", "Striker.AutoDribble", 3, self._strikerToggles)
            self:_makeActionBtn(strikerRow, "Q_FLICK", Color3.fromRGB(165, 92, 235), 4, function()
                self._ctx.Automation.Striker:TriggerFlickCombo()
            end)
            self:_makeQuickToggle(strikerRow, "Q_STAMINA", "Striker.StaminaGuard", 5, self._strikerToggles)

            local gkRow = createRoleRow("GoalkeeperQuickRow")
            self:_makeQuickToggle(gkRow, "Q_AUTODIVE", "Goalkeeper.AutoDive", 1, self._gkToggles)
            self:_makeActionBtn(gkRow, "Q_SMARTDIVE", Color3.fromRGB(220, 92, 72), 2, function()
                self._ctx.Automation.Goalkeeper:TriggerSmartDive()
            end)
            self:_makeQuickToggle(gkRow, "Q_RUSH", "Goalkeeper.CloseRangeRush", 3, self._gkToggles)
            self:_makeQuickToggle(gkRow, "Q_COVER", "Goalkeeper.PreShotCoverage", 4, self._gkToggles)
            self:_makeQuickToggle(gkRow, "Q_POS", "Goalkeeper.PositionAssist", 5, self._gkToggles)

            self._quickBar = bar
            self._strikerRow = strikerRow
            self._gkRow = gkRow
            self._janitor:Add(bar, "Destroy")
            self:_updateHudScale()
        end

        function QuickHud:Render()
            self:_updateHudScale()
            local uiCfg = self._ctx.Store:Get("UI")
            local dashOpen = uiCfg.DashboardOpen == true
            local bypassOn = self._ctx.Store:Get("Meta.BypassMode") == true
            local monkeyOn = self._ctx.Store:Get("Meta.MonkeyPatchMode") == true

            self._floatBtn.Visible = uiCfg.ShowFloatingButton ~= false
            self._floatStroke.Color = monkeyOn and C.Danger or (dashOpen and C.Accent or C.Stroke)
            self._floatStatusDot.BackgroundColor3 = monkeyOn and C.Danger or (bypassOn and C.Success or C.Warning)

            self._telemetryPill.Visible = uiCfg.ShowTelemetryStrip == true
            self._quickBar.Visible = uiCfg.ShowQuickBar == true

            local isGk = self._ctx.Match:IsGoalkeeper()
            self._strikerRow.Visible = not isGk
            self._gkRow.Visible = isGk

            local ballSnap = self._ctx.Ball:GetSnapshot()
            local stamPct = math.round(self._ctx.Player:GetStamina() * 100)
            local roleTag = isGk and "GK" or "STRIKER"
            local statusTxt = isGk
                and self._ctx.Automation.Goalkeeper:GetStatus()
                or self._ctx.Automation.Striker:GetStatus()

            self._telemetryLabel.Text = string.format(
                "LOUIS v%s [%s] • %.0f st/s • Stam %d%% • %s",
                LouisHub.Version,
                roleTag,
                ballSnap.Speed or 0,
                stamPct,
                tostring(statusTxt)
            )
        end

        function QuickHud:Destroy()
            self._janitor:Destroy()
        end

        return QuickHud
    end)

    --========================================================================
    -- MODULE: UI/Dashboard (Clean Bilingual Labels + Dmc GK & Dribble Controls)
    --========================================================================
    LouisHub.Define("UI/Dashboard", function(Require)
        local Janitor = Require("Core/Janitor")
        local Theme = Require("UI/Theme")
        local Components = Require("UI/Components")

        local C = Theme.Colors
        local F = Theme.Fonts

        local Dashboard = {}
        Dashboard.__index = Dashboard

        local FULL_HEIGHT = 412
        local MINI_HEIGHT = 42

        function Dashboard.new(ctx, rootGui, toastManager)
            local self = setmetatable({
                _janitor = Janitor.new(),
                _ctx = ctx,
                _rootGui = rootGui,
                _toast = toastManager,
                _window = nil,
                _uiScale = nil,
                _tabBar = nil,
                _content = nil,
                _minBtn = nil,
                _tabs = {},
                _tabButtons = {},
                _activeTab = "STRIKER",
                _telemetryCardLbl = nil,
                _profileListLbl = nil,
                _isDraggingOrSliding = false,
            }, Dashboard)
            self:_build()
            return self
        end

        function Dashboard:IsInteracting()
            return self._isDraggingOrSliding == true
        end

        function Dashboard:_getTargetScale()
            local cam = workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local userScale = math.clamp(self._ctx.Store:Get("UI.HudScale") or 1.0, 0.7, 1.35)
            local autoFit = 1.0
            if vp.Y < 500 or vp.X < 680 then
                autoFit = math.clamp(math.min(vp.Y / 470, vp.X / 540), 0.65, 1.0)
            end
            return userScale * autoFit
        end

        function Dashboard:_updateViewportScale()
            if not self._uiScale then
                return
            end
            self._uiScale.Scale = self:_getTargetScale()
        end

        function Dashboard:_switchTab(tabName)
            self._activeTab = tabName
            for name, page in pairs(self._tabs) do
                page.Visible = (name == tabName)
            end
            for name, btn in pairs(self._tabButtons) do
                local active = (name == tabName)
                btn.BackgroundColor3 = active and C.AccentDark or C.BgControl
                btn.TextColor3 = active and C.TextPrimary or C.TextMuted
            end
        end

        function Dashboard:_createPage(container, tabName)
            local page = Instance.new("ScrollingFrame")
            page.Name = "Page_" .. tabName
            page.Size = UDim2.fromScale(1, 1)
            page.BackgroundTransparency = 1
            page.BorderSizePixel = 0
            page.ScrollBarThickness = 4
            page.ScrollBarImageColor3 = C.Accent
            page.CanvasSize = UDim2.fromOffset(0, 0)
            page.AutomaticCanvasSize = Enum.AutomaticSize.Y
            page.Visible = false
            page.Parent = container

            local pad = Instance.new("UIPadding")
            pad.PaddingLeft = UDim.new(0, 10)
            pad.PaddingRight = UDim.new(0, 12)
            pad.PaddingTop = UDim.new(0, 8)
            pad.PaddingBottom = UDim.new(0, 14)
            pad.Parent = page

            local list = Instance.new("UIListLayout")
            list.SortOrder = Enum.SortOrder.LayoutOrder
            list.Padding = UDim.new(0, 6)
            list.Parent = page

            local function syncCanvas()
                page.CanvasSize = UDim2.fromOffset(0, list.AbsoluteContentSize.Y + 24)
            end
            self._janitor:Connect(list:GetPropertyChangedSignal("AbsoluteContentSize"), syncCanvas)
            task.defer(syncCanvas)

            self._tabs[tabName] = page
            return page
        end

        function Dashboard:_applyMinimizedState(minimized, instant)
            local isMin = minimized == true
            if self._minBtn then
                self._minBtn.Text = isMin and "+" or "-"
            end
            if self._tabBar then
                self._tabBar.Visible = not isMin
            end
            if self._content then
                self._content.Visible = not isMin
            end
            local targetSize = UDim2.fromOffset(476, isMin and MINI_HEIGHT or FULL_HEIGHT)
            if instant then
                self._window.Size = targetSize
            else
                Components.Tween(self._window, 0.16, { Size = targetSize })
            end
        end

        function Dashboard:_build()
            local store = self._ctx.Store
            local locale = self._ctx.Locale

            local function setInteracting(active)
                self._isDraggingOrSliding = active == true
            end

            local win = Instance.new("Frame")
            win.Name = "LouisHub_Dashboard"
            win.AnchorPoint = Vector2.new(0.5, 0.5)
            win.Position = UDim2.fromScale(0.5, 0.5)
            win.Size = UDim2.fromOffset(476, FULL_HEIGHT)
            win.BackgroundColor3 = C.BgMain
            win.BackgroundTransparency = 1 - math.clamp(store:Get("UI.HudOpacity") or 0.94, 0.4, 1)
            win.ClipsDescendants = true
            win.Visible = store:Get("UI.DashboardOpen") == true
            win.Parent = self._rootGui
            Components.Round(win, 12)
            Components.Stroke(win, C.Accent, 1.5, 0.25)

            local uiScale = Instance.new("UIScale")
            uiScale.Parent = win
            self._uiScale = uiScale
            self._window = win
            self._janitor:Add(win, "Destroy")

            -- Top Header
            local header = Instance.new("Frame")
            header.Name = "Header"
            header.Size = UDim2.new(1, 0, 0, 42)
            header.BackgroundColor3 = C.BgCard
            header.BorderSizePixel = 0
            header.Parent = win
            Components.Round(header, 12)

            local headerFix = Instance.new("Frame")
            headerFix.Position = UDim2.new(0, 0, 1, -10)
            headerFix.Size = UDim2.new(1, 0, 0, 10)
            headerFix.BackgroundColor3 = C.BgCard
            headerFix.BorderSizePixel = 0
            headerFix.Parent = header

            local brandLbl = Instance.new("TextLabel")
            brandLbl.Position = UDim2.fromOffset(14, 4)
            brandLbl.Size = UDim2.new(1, -110, 0, 18)
            brandLbl.BackgroundTransparency = 1
            brandLbl.Font = F.Bold
            brandLbl.TextSize = 14
            brandLbl.TextXAlignment = Enum.TextXAlignment.Left
            brandLbl.TextColor3 = C.TextPrimary
            brandLbl.Text = "LOUIS HUB"
            brandLbl.Parent = header

            local subBrand = Instance.new("TextLabel")
            subBrand.Position = UDim2.fromOffset(14, 21)
            subBrand.Size = UDim2.new(1, -110, 0, 14)
            subBrand.BackgroundTransparency = 1
            subBrand.Font = F.Regular
            subBrand.TextSize = 10
            subBrand.TextXAlignment = Enum.TextXAlignment.Left
            subBrand.TextColor3 = C.Accent
            subBrand.Text = "Illegal Soccer Suite  •  v" .. LouisHub.Version
            subBrand.Parent = header

            local minBtn = Instance.new("TextButton")
            minBtn.AnchorPoint = Vector2.new(1, 0.5)
            minBtn.Position = UDim2.new(1, -42, 0.5, 0)
            minBtn.Size = UDim2.fromOffset(26, 26)
            minBtn.BackgroundColor3 = C.BgControl
            minBtn.AutoButtonColor = false
            minBtn.Font = F.Bold
            minBtn.TextSize = 14
            minBtn.TextColor3 = C.TextPrimary
            minBtn.Text = "-"
            minBtn.Parent = header
            Components.Round(minBtn, 7)
            self._minBtn = minBtn

            self._janitor:Connect(minBtn.MouseButton1Click, function()
                store:Set("UI.DashboardMinimized", not (store:Get("UI.DashboardMinimized") == true))
            end)

            local closeBtn = Instance.new("TextButton")
            closeBtn.AnchorPoint = Vector2.new(1, 0.5)
            closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
            closeBtn.Size = UDim2.fromOffset(26, 26)
            closeBtn.BackgroundColor3 = C.BgControl
            closeBtn.AutoButtonColor = false
            closeBtn.Font = F.Bold
            closeBtn.TextSize = 12
            closeBtn.TextColor3 = C.TextPrimary
            closeBtn.Text = "X"
            closeBtn.Parent = header
            Components.Round(closeBtn, 7)

            self._janitor:Connect(closeBtn.MouseButton1Click, function()
                self:SetVisible(false)
            end)

            Components.MakeDraggable(header, win, self._janitor, nil, nil, nil, setInteracting)

            -- Tab Bar
            local tabBar = Instance.new("Frame")
            tabBar.Position = UDim2.fromOffset(10, 48)
            tabBar.Size = UDim2.new(1, -20, 0, 30)
            tabBar.BackgroundTransparency = 1
            tabBar.Parent = win
            self._tabBar = tabBar

            local tabLayout = Instance.new("UIListLayout")
            tabLayout.FillDirection = Enum.FillDirection.Horizontal
            tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
            tabLayout.Padding = UDim.new(0, 6)
            tabLayout.Parent = tabBar

            local tabDefs = {
                { Id = "STRIKER", Key = "TAB_STRIKER" },
                { Id = "GOALKEEPER", Key = "TAB_GK" },
                { Id = "RADAR & 3D", Key = "TAB_VISUALS" },
                { Id = "CONFIG", Key = "TAB_CONFIG" },
            }
            for idx, def in ipairs(tabDefs) do
                local tb = Instance.new("TextButton")
                tb.Name = "Tab_" .. def.Id
                tb.LayoutOrder = idx
                tb.Size = UDim2.new(0.25, -5, 1, 0)
                tb.BackgroundColor3 = C.BgControl
                tb.AutoButtonColor = false
                tb.Font = F.Bold
                tb.TextSize = 11
                tb.TextColor3 = C.TextMuted
                tb.Parent = tabBar
                Components.Round(tb, 7)
                Components.Stroke(tb, C.Stroke, 1, 0.3)
                Components.BindLocaleText(tb, store, self._janitor, locale, def.Key)

                self._tabButtons[def.Id] = tb
                self._janitor:Connect(tb.MouseButton1Click, function()
                    self:_switchTab(def.Id)
                end)
            end

            -- Content Frame
            local content = Instance.new("Frame")
            content.Position = UDim2.fromOffset(6, 84)
            content.Size = UDim2.new(1, -12, 1, -90)
            content.BackgroundColor3 = Color3.fromRGB(16, 21, 30)
            content.BorderSizePixel = 0
            content.Parent = win
            Components.Round(content, 9)
            Components.Stroke(content, C.Stroke, 1, 0.4)
            self._content = content

            --================================================================
            -- TAB 1: STRIKER
            --================================================================
            local pStriker = self:_createPage(content, "STRIKER")
            local o = 1
            local function nextOrder()
                o = o + 1
                return o
            end

            Components.SectionHeader(pStriker, store, self._janitor, locale, "SEC_SHOOT", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTOSHOOT", "Striker.AutoShoot", nextOrder(), "SUB_AUTOSHOOT")
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_SHOTMODE", "Striker.ShotMode", { "SmartAuto", "Direct", "FlickBicycle" }, nextOrder())
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_PLACEMENT", "Striker.ShotPlacement", { "AntiGK", "SmartCorner", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "CenterLow" }, nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ANTIGK_GATE", "Striker.AntiGKReachCheck", nextOrder(), "SUB_ANTIGK_GATE")
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_ANTIGK_MARGIN", "Striker.AntiGKMinMarginStuds", 2.0, 12.0, 0.5, " st", nextOrder(), setInteracting)
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_LOCK_AIM", "Striker.LockAimDuringShot", nextOrder(), "SUB_LOCK_AIM")
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_RANGE_MODE", "Striker.RangeMode", { "Smart", "Custom" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MIN_SHOOT", "Striker.MinShootDistance", 0, 50, 1, " st", nextOrder(), setInteracting)
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MAX_SHOOT", "Striker.MaxShootDistance", 20, 100, 1, " st", nextOrder(), setInteracting)
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_QUICKSNAP", "Striker.QuickSnapDistance", 5, 25, 1, " st", nextOrder(), setInteracting)
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_POWER_MODE", "Striker.PowerMode", { "Adaptive", "Full", "Manual" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MANUAL_POWER", "Striker.ManualPowerPercent", 30, 100, 1, "%", nextOrder(), setInteracting)
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_CURVE", "Striker.AutoCurveBypass", nextOrder(), "SUB_AUTO_CURVE")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ANTI_BLOCK", "Striker.AntiBlockGate", nextOrder(), "SUB_ANTI_BLOCK")

            Components.SectionHeader(pStriker, store, self._janitor, locale, "SEC_VOLLEY", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_VOLLEY", "Striker.AutoVolley", nextOrder(), "SUB_AUTO_VOLLEY")
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_VOLLEY_PLACE", "Striker.VolleyPlacement", { "AntiGK", "SmartCorner", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "CenterLow" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_VOLLEY_DIST", "Striker.VolleyMaxDistance", 20, 100, 1, " st", nextOrder(), setInteracting)
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ALLOW_BICYCLE", "Striker.AllowBicycleShot", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_JUMP_BIKE", "Striker.AutoJumpForBicycle", nextOrder(), "SUB_AUTO_JUMP_BIKE")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ALLOW_HEADBUTT", "Striker.AllowHeadbutt", nextOrder())

            Components.SectionHeader(pStriker, store, self._janitor, locale, "SEC_DRIBBLE", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_DRIBBLE", "Striker.AutoDribble", nextOrder(), "SUB_AUTO_DRIBBLE")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_PASS_RADAR", "Striker.PassLaneRadar", nextOrder(), "SUB_PASS_RADAR")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_CURVE_GUIDE", "Striker.CurveGuide", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_STAMINA_GUARD", "Striker.StaminaGuard", nextOrder(), "SUB_STAMINA_GUARD")
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_STAMINA_FLOOR", "Striker.StaminaFloorPercent", 3, 35, 1, "%", nextOrder(), setInteracting)
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_TACKLE_RING", "Striker.TackleReachRing", nextOrder())

            --================================================================
            -- TAB 2: GOALKEEPER (Complete Dmc Goalkeeper + Louis Advisor)
            --================================================================
            local pGk = self:_createPage(content, "GOALKEEPER")
            o = 1
            Components.SectionHeader(pGk, store, self._janitor, locale, "SEC_GK_SAVE", nextOrder())
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_AUTO_DIVE", "Goalkeeper.AutoDive", nextOrder(), "SUB_AUTO_DIVE")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_CLOSE_RUSH", "Goalkeeper.CloseRangeRush", nextOrder(), "SUB_CLOSE_RUSH")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_HIGH_JUMPS", "Goalkeeper.HighBallJumps", nextOrder(), "SUB_HIGH_JUMPS")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_JUMP_THEN_DIVE", "Goalkeeper.JumpThenDive", nextOrder(), "SUB_JUMP_THEN_DIVE")
            Components.Selector(
                pGk,
                store,
                self._janitor,
                locale,
                "LBL_DIVE_DIRECTION",
                "Goalkeeper.DiveFilter",
                { "SMART", "FORWARD", "LEFT", "RIGHT", "SIDES" },
                nextOrder(),
                { SMART = "Smart", FORWARD = "Forward", LEFT = "Left", RIGHT = "Right", SIDES = "Sides" }
            )
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_BACK_RECOVERY", "Goalkeeper.BackwardRecovery", nextOrder(), "SUB_BACK_RECOVERY")

            Components.SectionHeader(pGk, store, self._janitor, locale, "SEC_GK_POS", nextOrder())
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_POS_ASSIST", "Goalkeeper.PositionAssist", nextOrder(), "SUB_POS_ASSIST")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_PRESHOT_COVERAGE", "Goalkeeper.PreShotCoverage", nextOrder(), "SUB_PRESHOT_COVERAGE")
            Components.Selector(
                pGk,
                store,
                self._janitor,
                locale,
                "LBL_POS_MODE",
                "Goalkeeper.PositionMode",
                { "THREATS", "HOME_AND_THREATS" },
                nextOrder(),
                { THREATS = "Threats Only", HOME_AND_THREATS = "Home + Threats" }
            )
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_RESPECT_MANUAL", "Goalkeeper.RespectManualMovement", nextOrder(), "SUB_RESPECT_MANUAL")

            Components.SectionHeader(pGk, store, self._janitor, locale, "SEC_GK_DIST", nextOrder())
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_PRESHOT_ALERT", "Goalkeeper.PreShotThreatAlert", nextOrder(), "SUB_PRESHOT_ALERT")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_DIVE_ADVISOR", "Goalkeeper.DiveAdvisor", nextOrder(), "SUB_DIVE_ADVISOR")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_CLEAR_GUARD", "Goalkeeper.ClearGuard", nextOrder(), "SUB_CLEAR_GUARD")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_GK_BADGE", "Goalkeeper.GKZoneBadge", nextOrder())
            Components.Button(pGk, store, self._janitor, locale, "BTN_SMART_DIVE", C.AccentDark, C.TextPrimary, nextOrder(), function()
                self._ctx.Automation.Goalkeeper:TriggerSmartDive()
            end)

            --================================================================
            -- TAB 3: RADAR & 3D
            --================================================================
            local pVis = self:_createPage(content, "RADAR & 3D")
            o = 1
            Components.SectionHeader(pVis, store, self._janitor, locale, "SEC_RADAR2D", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_ENABLE_RADAR", "Visuals.Radar2DEnabled", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_RADAR_SIZE", "Visuals.RadarSize", 120, 250, 4, " px", nextOrder(), setInteracting)
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_RADAR_OPACITY", "Visuals.RadarOpacity", 0.3, 1.0, 0.05, "", nextOrder(), setInteracting)

            Components.SectionHeader(pVis, store, self._janitor, locale, "SEC_TRAJ3D", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_TRAJ_3D", "Visuals.Trajectory3DEnabled", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_MAX_BOUNCE", "Visuals.TrajectoryMaxBounces", 0, 3, 1, "", nextOrder(), setInteracting)
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_REBOUND_MARKER", "Visuals.ShowReboundMarker", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_GOAL_MARKER", "Visuals.ShowGoalTargetMarker", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_DEBUG_OVERLAYS", "Visuals.ShowDebugOverlays", nextOrder())

            Components.SectionHeader(pVis, store, self._janitor, locale, "SEC_HUD_LAYOUT", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_FLOAT", "UI.ShowFloatingButton", nextOrder(), "SUB_SHOW_FLOAT")
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_QUICKBAR", "UI.ShowQuickBar", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_TELEMETRY", "UI.ShowTelemetryStrip", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_LOCK_HUD", "UI.HudLocked", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_DASH_SCALE", "UI.HudScale", 0.7, 1.35, 0.05, "x", nextOrder(), setInteracting)
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_DASH_OPACITY", "UI.HudOpacity", 0.5, 1.0, 0.02, "", nextOrder(), setInteracting)

            --================================================================
            -- TAB 4: CONFIG, MONKEY PATCH & LANGUAGE
            --================================================================
            local pCfg = self:_createPage(content, "CONFIG")
            o = 1
            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_TELEMETRY", nextOrder())

            local telBox = Instance.new("Frame")
            telBox.LayoutOrder = nextOrder()
            telBox.Size = UDim2.new(1, 0, 0, 96)
            telBox.BackgroundColor3 = C.BgCard
            telBox.BorderSizePixel = 0
            telBox.Parent = pCfg
            Components.Round(telBox, 8)
            Components.Stroke(telBox, C.Stroke, 1, 0.3)

            local telLbl = Instance.new("TextLabel")
            telLbl.Position = UDim2.fromOffset(10, 6)
            telLbl.Size = UDim2.new(1, -20, 1, -12)
            telLbl.BackgroundTransparency = 1
            telLbl.Font = F.Regular
            telLbl.TextSize = 11
            telLbl.TextXAlignment = Enum.TextXAlignment.Left
            telLbl.TextYAlignment = Enum.TextYAlignment.Top
            telLbl.TextWrapped = true
            telLbl.TextColor3 = C.TextPrimary
            telLbl.Text = "Initializing telemetry..."
            telLbl.Parent = telBox
            self._telemetryCardLbl = telLbl

            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_LANGUAGE", nextOrder())
            Components.Selector(
                pCfg,
                store,
                self._janitor,
                locale,
                "LBL_LANGUAGE",
                "Meta.Language",
                { "EN", "ID" },
                nextOrder(),
                { EN = "English", ID = "Bahasa Indonesia" }
            )

            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_ENGINE", nextOrder())
            Components.Toggle(pCfg, store, self._janitor, locale, "LBL_BYPASS_MODE", "Meta.BypassMode", nextOrder(), "SUB_BYPASS_MODE")

            Components.WarningBanner(
                pCfg,
                store,
                self._janitor,
                locale,
                "WARN_MONKEY_TITLE",
                "WARN_MONKEY_BODY",
                "Meta.MonkeyPatchMode",
                nextOrder()
            )
            Components.Toggle(
                pCfg,
                store,
                self._janitor,
                locale,
                "LBL_MONKEY_PATCH",
                "Meta.MonkeyPatchMode",
                nextOrder(),
                "SUB_MONKEY_PATCH",
                true
            )

            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_CONFIG_IO", nextOrder())

            local profBox = Instance.new("Frame")
            profBox.LayoutOrder = nextOrder()
            profBox.Size = UDim2.new(1, 0, 0, 36)
            profBox.BackgroundColor3 = C.BgCard
            profBox.BorderSizePixel = 0
            profBox.Parent = pCfg
            Components.Round(profBox, 8)
            Components.Stroke(profBox, C.Stroke, 1, 0.35)

            local profInput = Instance.new("TextBox")
            profInput.Position = UDim2.fromOffset(10, 4)
            profInput.Size = UDim2.new(0.62, -10, 1, -8)
            profInput.BackgroundColor3 = C.BgControl
            profInput.ClearTextOnFocus = false
            profInput.Font = F.Bold
            profInput.TextSize = 11
            profInput.TextColor3 = C.TextPrimary
            profInput.PlaceholderText = tr(self._ctx, "LBL_PROFILE_PH")
            profInput.Text = tostring(store:Get("Meta.ActiveProfile") or "Default")
            profInput.Parent = profBox
            Components.Round(profInput, 6)

            self._janitor:Add(store:OnChanged("Meta.Language", function()
                if profInput and profInput.Parent then
                    profInput.PlaceholderText = tr(self._ctx, "LBL_PROFILE_PH")
                end
            end))

            local cycleBtn = Instance.new("TextButton")
            cycleBtn.AnchorPoint = Vector2.new(1, 0.5)
            cycleBtn.Position = UDim2.new(1, -8, 0.5, 0)
            cycleBtn.Size = UDim2.new(0.36, -6, 0, 26)
            cycleBtn.BackgroundColor3 = C.BgControl
            cycleBtn.AutoButtonColor = false
            cycleBtn.Font = F.Bold
            cycleBtn.TextSize = 10
            cycleBtn.TextColor3 = C.Accent
            cycleBtn.Parent = profBox
            Components.Round(cycleBtn, 6)
            Components.BindLocaleText(cycleBtn, store, self._janitor, locale, "BTN_LIST_PROFILES")

            local profListLbl = Instance.new("TextLabel")
            profListLbl.LayoutOrder = nextOrder()
            profListLbl.Size = UDim2.new(1, 0, 0, 18)
            profListLbl.BackgroundTransparency = 1
            profListLbl.Font = F.Regular
            profListLbl.TextSize = 10
            profListLbl.TextXAlignment = Enum.TextXAlignment.Left
            profListLbl.TextColor3 = C.TextMuted
            profListLbl.Parent = pCfg
            self._profileListLbl = profListLbl

            local function updateProfileLabel()
                local prefix = tr(self._ctx, "LBL_SAVED_PREFIX")
                profListLbl.Text = prefix .. " " .. table.concat(store:ListProfiles(), ", ")
            end
            updateProfileLabel()
            self._janitor:Add(store:OnChanged("Meta.Language", updateProfileLabel))

            self._janitor:Connect(cycleBtn.MouseButton1Click, function()
                local list = store:ListProfiles()
                updateProfileLabel()
                local cur = profInput.Text
                local idx = 1
                for i, name in ipairs(list) do
                    if name == cur then
                        idx = i
                        break
                    end
                end
                profInput.Text = list[(idx % #list) + 1] or "Default"
            end)

            Components.Button(pCfg, store, self._janitor, locale, "BTN_SAVE_CFG", C.AccentDark, C.TextPrimary, nextOrder(), function()
                local okSave, savedName = store:SaveConfig(profInput.Text)
                profInput.Text = savedName
                updateProfileLabel()
                self._toast:Push(tr(self._ctx, okSave and "TOAST_SAVED" or "TOAST_SAVED_MEM", savedName), C.Success)
            end)

            Components.Button(pCfg, store, self._janitor, locale, "BTN_LOAD_CFG", C.BgControl, C.TextPrimary, nextOrder(), function()
                local okLoad, res = store:LoadConfig(profInput.Text)
                if okLoad then
                    profInput.Text = res
                    updateProfileLabel()
                    self._toast:Push(tr(self._ctx, "TOAST_LOADED", res), C.Accent)
                else
                    self._toast:Push(tr(self._ctx, "TOAST_LOAD_FAIL", tostring(res)), C.Danger)
                end
            end)

            Components.Button(pCfg, store, self._janitor, locale, "BTN_DEL_PROFILE", C.BgControl, C.Warning, nextOrder(), function()
                local okDel, err = store:DeleteProfile(profInput.Text)
                updateProfileLabel()
                if okDel then
                    profInput.Text = store:Get("Meta.ActiveProfile") or "Default"
                    self._toast:Push(tr(self._ctx, "TOAST_DELETED"), C.Warning)
                else
                    self._toast:Push(tostring(err), C.Danger)
                end
            end)

            Components.Button(pCfg, store, self._janitor, locale, "BTN_RESET_DEF", C.BgControl, C.TextPrimary, nextOrder(), function()
                store:ResetToDefaults()
                updateProfileLabel()
                self._toast:Push(tr(self._ctx, "TOAST_RESET"), C.Warning)
            end)

            Components.Toggle(pCfg, store, self._janitor, locale, "LBL_AUTOSAVE", "Meta.AutoSave", nextOrder())
            Components.Toggle(pCfg, store, self._janitor, locale, "LBL_AUTOLOAD", "Meta.AutoLoad", nextOrder())

            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_KEYBINDS", nextOrder())
            Components.Keybind(pCfg, store, self._janitor, locale, "LBL_KEY_MENU", "UI.ToggleKey", nextOrder())
            Components.Keybind(pCfg, store, self._janitor, locale, "LBL_KEY_FLICK", "Striker.FlickComboKey", nextOrder())
            Components.Keybind(pCfg, store, self._janitor, locale, "LBL_KEY_GKDIVE", "Goalkeeper.SmartDiveKey", nextOrder())

            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_SESSION", nextOrder())
            Components.Button(pCfg, store, self._janitor, locale, "BTN_UNLOAD", Color3.fromRGB(130, 32, 38), C.TextPrimary, nextOrder(), function()
                LouisHub.Destroy()
            end)

            self:_switchTab("STRIKER")
            self:_updateViewportScale()
            self:_applyMinimizedState(store:Get("UI.DashboardMinimized") == true, true)

            self._janitor:Add(store:OnChanged("UI.HudScale", function()
                self:_updateViewportScale()
            end))
            self._janitor:Add(store:OnChanged("UI.DashboardMinimized", function(minState)
                self:_applyMinimizedState(minState == true, false)
            end))
            self._janitor:Add(store:OnChanged("UI.DashboardOpen", function(open)
                local show = open == true
                if show then
                    local targetScale = self:_getTargetScale()
                    self._uiScale.Scale = targetScale * 0.92
                    self._window.Visible = true
                    Components.Tween(self._uiScale, 0.14, { Scale = targetScale })
                else
                    self._window.Visible = false
                end
            end))
            self._janitor:Add(store:OnChanged("UI.HudOpacity", function(alpha)
                local a = math.clamp(alpha or 0.94, 0.4, 1)
                self._window.BackgroundTransparency = 1 - a
            end))
            self._janitor:Add(store:OnChanged("Meta.BypassMode", function(on)
                self._toast:Push(tr(self._ctx, on and "TOAST_BYPASS_ON" or "TOAST_BYPASS_OFF"), on and C.Success or C.Warning)
            end))
            self._janitor:Add(store:OnChanged("Meta.MonkeyPatchMode", function(on)
                self._toast:Push(
                    tr(self._ctx, on and "TOAST_MONKEY_ON" or "TOAST_MONKEY_OFF"),
                    on and C.Danger or C.Success,
                    on and 4.2 or 2.4
                )
            end))
            self._janitor:Add(store:OnChanged("Meta.Language", function()
                self:RenderTelemetry()
            end))

            local cam = workspace.CurrentCamera
            if cam then
                self._janitor:Connect(cam:GetPropertyChangedSignal("ViewportSize"), function()
                    self:_updateViewportScale()
                end)
            end
        end

        function Dashboard:SetVisible(visible)
            self._ctx.Store:Set("UI.DashboardOpen", visible == true)
        end

        function Dashboard:Toggle()
            self:SetVisible(not (self._ctx.Store:Get("UI.DashboardOpen") == true))
        end

        function Dashboard:RenderTelemetry()
            if not (self._window and self._window.Visible and self._telemetryCardLbl) then
                return
            end
            if self._ctx.Store:Get("UI.DashboardMinimized") == true then
                return
            end

            local stats = self._ctx.Scheduler:GetStats()
            local ballSnap = self._ctx.Ball:GetSnapshot()
            local role = self._ctx.Match:GetRoleName()
            local zoneTxt = "-"
            local sol = self._ctx.Engines.GoalSolver:GetLastSolution()
            if sol and sol.Zone then
                zoneTxt = string.format("%s (%.0fst | +%.1f)", tostring(sol.TargetLabel or sol.Zone.Zone), sol.Zone.Distance or 0, sol.GKSaveMargin or 0)
            end

            local bypassOn = self._ctx.Store:Get("Meta.BypassMode") == true
            local monkeyOn = self._ctx.Store:Get("Meta.MonkeyPatchMode") == true
            local hookCount = self._ctx.HookGuard and self._ctx.HookGuard:GetWrappedCount() or 0
            local engineTxt = string.format("Scoped(%s) | MP(%s) [%d]",
                bypassOn and "ON" or "OFF",
                monkeyOn and "ON" or "OFF",
                hookCount
            )
            local fileMode = self._ctx.Store:IsFilePersistenceAvailable() and "Disk JSON" or "Memory"
            local dribbleStatus = self._ctx.Automation.Dribble and self._ctx.Automation.Dribble:GetStatus() or "OFF"
            local gkStatus = self._ctx.Automation.Goalkeeper and self._ctx.Automation.Goalkeeper:GetStatus() or "OFF"

            self._telemetryCardLbl.Text = string.format(
                "Role: %s  |  Team: %s  |  Save: %s\nEngine: %s  |  Ball: %s (%.1f st/s)\nShot Target: %s\nDmc GK: %s  |  Dmc Dribble: %s\nHeartbeat: %.2f ms  |  Render: %.2f ms",
                role,
                tostring(self._ctx.Match:GetLocalTeamName() or "None"),
                fileMode,
                engineTxt,
                tostring(ballSnap.Mode),
                ballSnap.Speed or 0,
                zoneTxt,
                tostring(gkStatus),
                tostring(dribbleStatus),
                stats.LastHeartbeatMs or 0,
                stats.LastRenderMs or 0
            )
        end

        function Dashboard:Destroy()
            self._janitor:Destroy()
        end

        return Dashboard
    end)

    --========================================================================
    -- BOOTSTRAP PART 4
    --========================================================================
    local ctx = LouisHub.Context
    local ToastManagerClass = LouisHub.Require("UI/ToastManager")
    local QuickHudClass = LouisHub.Require("UI/QuickHud")
    local DashboardClass = LouisHub.Require("UI/Dashboard")

    local toastManager = ToastManagerClass.new(ctx.RootGui)
    local dashboard = nil
    local quickHud = QuickHudClass.new(ctx, ctx.RootGui, function()
        if dashboard then
            dashboard:Toggle()
        end
    end)
    dashboard = DashboardClass.new(ctx, ctx.RootGui, toastManager)

    ctx.UI = {
        Toast = toastManager,
        QuickHud = quickHud,
        Dashboard = dashboard,
    }

    -- Wire UI hit-testing & busy flags into Dmc engines
    local function isInputOverLouisUI(input)
        if not (ctx.RootGui and ctx.RootGui.Parent and input) then
            return false
        end
        local kind = input.UserInputType
        if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.MouseButton2
            and kind ~= Enum.UserInputType.MouseButton3 and kind ~= Enum.UserInputType.Touch then
            return false
        end
        local pt = input.Position
        for _, child in ipairs(ctx.RootGui:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible and child.Name ~= "LouisHub_Toasts" and child.Name ~= "LouisHub_GKAdvisor" then
                local p = child.AbsolutePosition
                local s = child.AbsoluteSize
                if pt.X >= p.X and pt.X <= p.X + s.X and pt.Y >= p.Y and pt.Y <= p.Y + s.Y then
                    return true
                end
            end
        end
        return false
    end

    if ctx.Automation and ctx.Automation.Dribble then
        ctx.Automation.Dribble:SetIgnoreInputFn(isInputOverLouisUI)
    end
    if ctx.Engines and ctx.Engines.DmcGK then
        ctx.Engines.DmcGK:SetUiBusyChecker(function()
            return dashboard and dashboard:IsInteracting()
        end)
    end

    ctx.Scheduler:AddRenderStep("LouisHub_UI", 0.05, function()
        quickHud:Render()
        dashboard:RenderTelemetry()
    end)

    local uiKeyConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        local toggleKeyName = ctx.Store:Get("UI.ToggleKey") or "RightShift"
        local keyEnum = Enum.KeyCode[toggleKeyName]
        if keyEnum and input.KeyCode == keyEnum then
            dashboard:Toggle()
        end
    end)

    LouisHub.OnDestroy(function()
        if uiKeyConn and uiKeyConn.Connected then
            uiKeyConn:Disconnect()
        end
        pcall(function() quickHud:Destroy() end)
        pcall(function() dashboard:Destroy() end)
        pcall(function() toastManager:Destroy() end)
    end)

    LouisHub.PartLoaded[4] = true

    toastManager:Push(
        tr(ctx, "TOAST_LOADED_BOOT", LouisHub.Version, ctx.Match:GetRoleName(), ctx.Store:Get("Meta.BypassMode") and "ON" or "OFF"),
        Color3.fromRGB(64, 196, 255),
        3.4
    )
    print(string.format("[LouisHub v%s] Part 4/4 initialized — Ready! Press %s or tap LOUIS / MENU.",
        LouisHub.Version,
        tostring(ctx.Store:Get("UI.ToggleKey"))
    ))
end
