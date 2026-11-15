--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.1.0
-- PART 1/4: RUNTIME, LOCALE (EN/ID), HOOKGUARD (WRAP + MONKEY PATCH),
--           STORE & GAME BRIDGES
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
        Version = "2.1.0",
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
    -- MODULE: Core/HookGuard (Scoped Wrapper + Toggleable Global MonkeyPatch)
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

            -- Prevent duplicate wrapping for the same tag/target/method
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
    -- MODULE: Core/Locale (Bilingual Dictionary: EN Default + ID)
    --========================================================================
    LouisHub.Define("Core/Locale", function()
        local Locale = {}

        local STRINGS = {
            EN = {
                TAB_STRIKER = "STRIKER",
                TAB_GK = "GOALKEEPER",
                TAB_VISUALS = "RADAR & 3D",
                TAB_CONFIG = "CONFIG",

                SEC_AUTO_SHOOT = "Auto Shoot & Anti-GK Targeting",
                SEC_AUTO_VOLLEY = "Auto Volley, Bicycle & Headbutt",
                SEC_DRIBBLE_STAM = "Swept-Corridor Dribble, Pass & Stamina",
                SEC_GK_THREAT = "Shot Threat & 8-Way Dive Assist",
                SEC_GK_DIST = "Goalkeeper Distribution & Zone",
                SEC_RADAR_2D = "2D Tactical Pitch Radar",
                SEC_WORLD_3D = "3D World Trajectory",
                SEC_HUD_LAYOUT = "HUD Layout & Persistent Controls",
                SEC_TELEMETRY = "Live Telemetry",
                SEC_ENGINE = "Execution & Override Engine",
                SEC_MONKEY_WARN = "HIGH RISK WARNING",
                SEC_PROFILES = "Config Save / Load (JSON)",
                SEC_KEYBINDS = "Keybinds",
                SEC_SESSION = "Session",

                OPT_AUTO_SHOOT = "Auto Shoot (When Carrying)",
                SUB_AUTO_SHOOT = "Automatically shoots toward the safest Anti-GK corner",
                OPT_SHOT_MODE = "Shot Mode",
                OPT_GOAL_PLACE = "Goal Placement",
                OPT_ANTIGK_GATE = "Anti-GK Reach Gate",
                SUB_ANTIGK_GATE = "Holds long shots if enemy GK covers every corner",
                OPT_ANTIGK_MARGIN = "Anti-GK Safe Margin",
                OPT_LOCK_AIM = "Lock Aim (Fallback Mode)",
                SUB_LOCK_AIM = "Locks camera during charge when Bypass Mode is OFF",
                OPT_RANGE_MODE = "Range Mode",
                OPT_MIN_SHOOT = "Min Shoot Distance",
                OPT_MAX_SHOOT = "Max Shoot Distance",
                OPT_QUICK_SNAP = "Quick Snap Distance",
                OPT_POWER_MODE = "Power Mode",
                OPT_MANUAL_POWER = "Manual Power %",
                OPT_AUTO_CURVE = "Auto Curve Bypass",
                SUB_AUTO_CURVE = "Applies optimal curve to bend around defenders/GK",
                OPT_ANTIBLOCK = "Anti-Block Shot Gate",
                SUB_ANTIBLOCK = "Holds shot if a defender blocks the ball path",

                OPT_AUTO_VOLLEY = "Auto Volley Shoot",
                SUB_AUTO_VOLLEY = "Automatically strikes incoming passes/flicks to open corners",
                OPT_VOLLEY_PLACE = "Volley Placement",
                OPT_VOLLEY_MAX = "Volley Max Distance",
                OPT_ALLOW_BICYCLE = "Allow Bicycle Shot",
                OPT_AUTO_JUMP_BIKE = "Auto Jump for Bicycle",
                SUB_AUTO_JUMP_BIKE = "Automatically jumps when a high ball arrives",
                OPT_ALLOW_HEADBUTT = "Allow Headbutt",

                OPT_AUTO_DRIBBLE = "Auto Dribble (Counter-Tackle)",
                SUB_AUTO_DRIBBLE = "Side-dodges automatically out of enemy slide corridor",
                OPT_DRIBBLE_RANGE = "Dribble Trigger Range",
                OPT_ONLY_FACING = "Only Facing Me",
                OPT_FLICK_FALLBACK = "Flick Fallback on Tackle",
                SUB_FLICK_FALLBACK = "Uses Rainbow Flick if Dodge is on cooldown",
                OPT_PASS_RADAR = "Pass Lane Radar",
                SUB_PASS_RADAR = "Highlights teammate with the cleanest pass lane",
                OPT_CURVE_GUIDE = "Curve & Endpoint Guide",
                OPT_STAMINA_GUARD = "Stamina Guard (Anti-Exhaust)",
                SUB_STAMINA_GUARD = "Cuts sprint before 0% to prevent 100% recovery lock",
                OPT_STAMINA_FLOOR = "Stop Sprint At %",
                OPT_TACKLE_RING = "Tackle Reach Ring (Off-Ball)",

                OPT_GK_PRESHOT = "Pre-Shot Threat Alert",
                SUB_GK_PRESHOT = "Predicts shot trajectory while enemy striker is charging",
                OPT_GK_ADVISOR = "8-Way Dive Advisor",
                SUB_GK_ADVISOR = "Displays best dive direction arrow & Assist lock status",
                OPT_GK_AUTODIVE = "Auto Dive Save",
                SUB_GK_AUTODIVE = "Auto-dives in the best intercept window (immune to WASD)",
                OPT_GK_AUTOJUMP = "Auto Jump High Ball",
                OPT_GK_BODYASSIST = "Volley Striker Body Assist",
                SUB_GK_BODYASSIST = "Anticipates strikers volley-locking near the box",
                OPT_GK_MINSPEED = "Min Ball Speed",
                OPT_GK_MAXMISS = "Max Dive Reach Miss",
                OPT_GK_MAXWINDOW = "Max Intercept Window",
                OPT_GK_CLEAR = "Clear Guard & Safe Pass",
                SUB_GK_CLEAR = "Monitors forced-clear timer & open teammates",
                OPT_GK_BADGE = "GK Zone Badge",
                BTN_SMART_DIVE = "Trigger Smart Dive Now",

                OPT_RADAR_EN = "Enable 2D Radar",
                OPT_RADAR_SIZE = "Radar Size",
                OPT_RADAR_OPACITY = "Radar Opacity",
                OPT_TRAJ_3D = "3D Ball Trajectory Arc",
                OPT_TRAJ_BOUNCE = "Max Bounce Preview",
                OPT_REBOUND_MARKER = "Rebound Drop Marker",
                OPT_TARGET_MARKER = "Goal Target 3D Marker",
                OPT_DEBUG_OVERLAY = "Show Dive Vector & Save Debug",

                OPT_SHOW_FLOAT = "Show Floating LOUIS Pill",
                SUB_SHOW_FLOAT = "Persistent pill to open/close menu anytime",
                OPT_SHOW_QUICK = "Show Quick Action Bar",
                OPT_SHOW_TELEM = "Show Top Telemetry Pill",
                OPT_HUD_LOCK = "Lock HUD Dragging",
                OPT_HUD_SCALE = "Dashboard Scale",
                OPT_HUD_OPACITY = "Dashboard Opacity",

                OPT_LANGUAGE = "Language / Bahasa",
                OPT_BYPASS_MODE = "Bypass Mode (Scoped Wrap)",
                SUB_BYPASS_MODE = "Default ON: Safe, temporary wrapper active only during auto-actions",
                OPT_MONKEY_PATCH = "True Monkey Patch Mode [HIGH RISK]",
                SUB_MONKEY_PATCH = "Default OFF: Globally patches live modules even for manual actions",
                WARN_MONKEY_PATCH = "WARNING: True Monkey Patch globally overwrites live game module functions (Reticle, AimAssist, Shoot, Spin, Dive, Dodge). This carries a VERY HIGH RISK of anti-exploit flags, server kicks/bans, or physics desync. Keep OFF unless you accept the risk.",

                LBL_PROFILE_PH = "Profile Name (e.g. Default)",
                BTN_LIST_PROFILES = "LIST PROFILES",
                BTN_SAVE_CFG = "Save Config",
                BTN_LOAD_CFG = "Load Config",
                BTN_DEL_CFG = "Delete Profile",
                BTN_RESET_CFG = "Reset Default Settings",
                OPT_AUTOSAVE = "Auto-Save Config",
                OPT_AUTOLOAD = "Auto-Load on Startup",
                OPT_KEY_TOGGLE = "Toggle Louis Hub Menu",
                OPT_KEY_FLICK = "Striker Flick Combo",
                OPT_KEY_DIVE = "Goalkeeper Smart Dive",
                BTN_UNLOAD = "UNLOAD LOUIS HUB",

                Q_SHOOT = "SHOOT",
                Q_VOLLEY = "VOLLEY",
                Q_DRIBBLE = "DRIBBLE",
                Q_FLICK = "FLICK SHOT",
                Q_STAMINA = "STAMINA",
                Q_AUTODIVE = "AUTO DIVE",
                Q_SMARTDIVE = "SMART DIVE",
                Q_THREAT = "THREAT",
                Q_ADVISOR = "ADVISOR",
                Q_CLEAR = "CLEAR",
                Q_MENU = "MENU",
                RADAR_TITLE = "LOUIS HUB RADAR",

                TOAST_BYPASS_ON = "Bypass Mode: Scoped Wrap ON",
                TOAST_BYPASS_OFF = "Bypass Mode: Safe Fallback OFF",
                TOAST_MP_ON = "HIGH RISK: True Monkey Patch ENABLED!",
                TOAST_MP_OFF = "True Monkey Patch DISABLED (Originals Restored)",
                TOAST_LANG = "Language switched to English",
                TOAST_SAVED_DISK = "Saved profile: ",
                TOAST_SAVED_MEM = "Saved in memory: ",
                TOAST_LOADED = "Loaded profile: ",
                TOAST_LOAD_FAIL = "Load failed: ",
                TOAST_DELETED = "Profile deleted",
                TOAST_RESET = "Config reset to defaults",
            },
            ID = {
                TAB_STRIKER = "STRIKER",
                TAB_GK = "KIPER",
                TAB_VISUALS = "RADAR & 3D",
                TAB_CONFIG = "CONFIG",

                SEC_AUTO_SHOOT = "Auto Shoot & Target Anti-Kiper",
                SEC_AUTO_VOLLEY = "Auto Volley, Salto & Sundulan",
                SEC_DRIBBLE_STAM = "Dribble Counter-Tackle, Umpan & Stamina",
                SEC_GK_THREAT = "Ancaman Tembakan & 8-Way Dive Assist",
                SEC_GK_DIST = "Distribusi Kiper & Zona",
                SEC_RADAR_2D = "Radar Lapangan Taktis 2D",
                SEC_WORLD_3D = "Lintasan Bola 3D",
                SEC_HUD_LAYOUT = "Tata Letak HUD & Kontrol Permanen",
                SEC_TELEMETRY = "Telemetri Langsung",
                SEC_ENGINE = "Engine Eksekusi & Override",
                SEC_MONKEY_WARN = "PERINGATAN RISIKO TINGGI",
                SEC_PROFILES = "Simpan / Muat Config (JSON)",
                SEC_KEYBINDS = "Tombol Pintas (Keybinds)",
                SEC_SESSION = "Sesi",

                OPT_AUTO_SHOOT = "Auto Shoot (Saat Bawa Bola)",
                SUB_AUTO_SHOOT = "Otomatis tembak ke sudut teraman dari kiper",
                OPT_SHOT_MODE = "Mode Tembakan",
                OPT_GOAL_PLACE = "Penempatan Gol",
                OPT_ANTIGK_GATE = "Filter Jangkauan Kiper",
                SUB_ANTIGK_GATE = "Tahan tembakan jauh jika kiper menutup semua sudut",
                OPT_ANTIGK_MARGIN = "Margin Aman Anti-Kiper",
                OPT_LOCK_AIM = "Kunci Kamera (Mode Fallback)",
                SUB_LOCK_AIM = "Kunci kamera saat charge jika Bypass Mode mati",
                OPT_RANGE_MODE = "Mode Jarak",
                OPT_MIN_SHOOT = "Jarak Tembak Min",
                OPT_MAX_SHOOT = "Jarak Tembak Maks",
                OPT_QUICK_SNAP = "Jarak Quick Snap",
                OPT_POWER_MODE = "Mode Kekuatan",
                OPT_MANUAL_POWER = "Kekuatan Manual %",
                OPT_AUTO_CURVE = "Auto Curve Bypass",
                SUB_AUTO_CURVE = "Tendangan melengkung otomatis melewati bek/kiper",
                OPT_ANTIBLOCK = "Filter Anti-Blok Bek",
                SUB_ANTIBLOCK = "Tahan tembakan jika bek tepat menghalangi jalur bola",

                OPT_AUTO_VOLLEY = "Auto Volley Shoot",
                SUB_AUTO_VOLLEY = "Otomatis sambut umpan / flick ke sudut kosong",
                OPT_VOLLEY_PLACE = "Penempatan Volley",
                OPT_VOLLEY_MAX = "Jarak Maks Volley",
                OPT_ALLOW_BICYCLE = "Izinkan Salto (Bicycle)",
                OPT_AUTO_JUMP_BIKE = "Lompat Otomatis untuk Salto",
                SUB_AUTO_JUMP_BIKE = "Otomatis lompat saat bola tinggi datang",
                OPT_ALLOW_HEADBUTT = "Izinkan Sundulan (Headbutt)",

                OPT_AUTO_DRIBBLE = "Auto Dribble (Hindari Tackle)",
                SUB_AUTO_DRIBBLE = "Dodge menyamping otomatis menjauhi koridor tackle",
                OPT_DRIBBLE_RANGE = "Jarak Pemicu Dribble",
                OPT_ONLY_FACING = "Hanya yang Mengarah ke Saya",
                OPT_FLICK_FALLBACK = "Cadangan Flick Saat Tackle",
                SUB_FLICK_FALLBACK = "Pakai Rainbow Flick jika Dodge sedang cooldown",
                OPT_PASS_RADAR = "Radar Jalur Umpan",
                SUB_PASS_RADAR = "Sorot rekan setim dengan jalur umpan terbersih",
                OPT_CURVE_GUIDE = "Garis Panduan Curve & Tujuan",
                OPT_STAMINA_GUARD = "Penjaga Stamina (Anti-Habis)",
                SUB_STAMINA_GUARD = "Putus sprint sebelum 0% agar tidak terkunci ke 100%",
                OPT_STAMINA_FLOOR = "Hentikan Sprint Di %",
                OPT_TACKLE_RING = "Cincin Jangkauan Tackle (Off-Ball)",

                OPT_GK_PRESHOT = "Peringatan Pra-Tembakan",
                SUB_GK_PRESHOT = "Prediksi arah & curve saat striker lawan charging",
                OPT_GK_ADVISOR = "Penasihat Dive 8-Arah",
                SUB_GK_ADVISOR = "Tampilkan panah arah dive terbaik & status Assist",
                OPT_GK_AUTODIVE = "Auto Dive Save",
                SUB_GK_AUTODIVE = "Otomatis dive di window terbaik (kebal drift WASD)",
                OPT_GK_AUTOJUMP = "Lompat Otomatis Bola Tinggi",
                OPT_GK_BODYASSIST = "Assist Badan Striker Volley",
                SUB_GK_BODYASSIST = "Antisipasi striker yang volley-lock di depan gawang",
                OPT_GK_MINSPEED = "Kecepatan Bola Min",
                OPT_GK_MAXMISS = "Maks Meleset Jangkauan Dive",
                OPT_GK_MAXWINDOW = "Window Intercept Maks",
                OPT_GK_CLEAR = "Penjaga Clear & Umpan Aman",
                SUB_GK_CLEAR = "Pantau timer forced-clear & rekan yang bebas",
                OPT_GK_BADGE = "Lencana Zona Kiper",
                BTN_SMART_DIVE = "Picu Smart Dive Sekarang",

                OPT_RADAR_EN = "Aktifkan Radar 2D",
                OPT_RADAR_SIZE = "Ukuran Radar",
                OPT_RADAR_OPACITY = "Transparansi Radar",
                OPT_TRAJ_3D = "Garis Lintasan Bola 3D",
                OPT_TRAJ_BOUNCE = "Maks Pantulan Preview",
                OPT_REBOUND_MARKER = "Penanda Titik Jatuh Bola",
                OPT_TARGET_MARKER = "Penanda 3D Target Gol",
                OPT_DEBUG_OVERLAY = "Tampilkan Vektor Dive & Debug",

                OPT_SHOW_FLOAT = "Tampilkan Tombol Apung LOUIS",
                SUB_SHOW_FLOAT = "Tombol permanen untuk buka/tutup menu kapan saja",
                OPT_SHOW_QUICK = "Tampilkan Quick Action Bar",
                OPT_SHOW_TELEM = "Tampilkan Strip Telemetri Atas",
                OPT_HUD_LOCK = "Kunci Geser HUD",
                OPT_HUD_SCALE = "Skala Dashboard",
                OPT_HUD_OPACITY = "Transparansi Dashboard",

                OPT_LANGUAGE = "Bahasa / Language",
                OPT_BYPASS_MODE = "Bypass Mode (Scoped Wrap)",
                SUB_BYPASS_MODE = "Default ON: Wrapper aman & sementara hanya saat auto-action",
                OPT_MONKEY_PATCH = "True Monkey Patch [RISIKO TINGGI]",
                SUB_MONKEY_PATCH = "Default OFF: Patch global modul live termasuk aksi manual",
                WARN_MONKEY_PATCH = "PERINGATAN: True Monkey Patch menimpa fungsi modul game secara global (Reticle, AimAssist, Shoot, Spin, Dive, Dodge). Risiko SANGAT BESAR terkena flag anti-exploit, kick/ban server, atau desync fisika. Biarkan OFF jika tidak yakin.",

                LBL_PROFILE_PH = "Nama Profil (cth. Default)",
                BTN_LIST_PROFILES = "DAFTAR PROFIL",
                BTN_SAVE_CFG = "Simpan Config",
                BTN_LOAD_CFG = "Muat Config",
                BTN_DEL_CFG = "Hapus Profil",
                BTN_RESET_CFG = "Reset ke Default",
                OPT_AUTOSAVE = "Simpan Otomatis Config",
                OPT_AUTOLOAD = "Muat Otomatis Saat Mulai",
                OPT_KEY_TOGGLE = "Buka/Tutup Menu Louis Hub",
                OPT_KEY_FLICK = "Kombo Flick Striker",
                OPT_KEY_DIVE = "Smart Dive Kiper",
                BTN_UNLOAD = "MATIKAN LOUIS HUB",

                Q_SHOOT = "TEMBAK",
                Q_VOLLEY = "VOLLEY",
                Q_DRIBBLE = "DRIBBLE",
                Q_FLICK = "FLICK",
                Q_STAMINA = "STAMINA",
                Q_AUTODIVE = "AUTO DIVE",
                Q_SMARTDIVE = "DIVE PINTAR",
                Q_THREAT = "ANCAMAN",
                Q_ADVISOR = "ARAH DIVE",
                Q_CLEAR = "CLEAR",
                Q_MENU = "MENU",
                RADAR_TITLE = "RADAR LOUIS HUB",

                TOAST_BYPASS_ON = "Bypass Mode: Scoped Wrap AKTIF",
                TOAST_BYPASS_OFF = "Bypass Mode: Fallback Aman MATI",
                TOAST_MP_ON = "RISIKO TINGGI: True Monkey Patch AKTIF!",
                TOAST_MP_OFF = "True Monkey Patch MATI (Fungsi Asli Dipulihkan)",
                TOAST_LANG = "Bahasa diubah ke Indonesia",
                TOAST_SAVED_DISK = "Profil tersimpan: ",
                TOAST_SAVED_MEM = "Tersimpan di memori: ",
                TOAST_LOADED = "Profil dimuat: ",
                TOAST_LOAD_FAIL = "Gagal memuat: ",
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

        function LocaleController:T(key)
            local lang = self:GetLang()
            local dict = STRINGS[lang] or STRINGS.EN
            return dict[key] or STRINGS.EN[key] or key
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
                Language = "EN", -- "EN" | "ID" (English Default)
                BypassMode = true, -- Scoped Table Wrapping (ON by default)
                MonkeyPatchMode = false, -- True Global Monkey Patch (OFF by default - HIGH RISK)
            },
            UI = {
                DashboardOpen = true, -- Visible on load so user sees UI immediately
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
                DribbleTriggerDistance = 17,
                DribbleOnlyFacingMe = true,
                FlickFallbackOnTackle = true,

                PassLaneRadar = true,
                CurveGuide = true,
                StaminaGuard = true,
                StaminaFloorPercent = 10,
                TackleReachRing = true,
            },
            Goalkeeper = {
                PreShotThreatAlert = true,
                DiveAdvisor = true,
                AutoDive = false,
                SmartDiveKey = "E",
                AutoJumpHighBall = true,
                DiveReactionMinSpeed = 20,
                MaxDiveMissStuds = 13,
                OptimalDiveWindowMax = 0.52,
                UseVolleyBodyAssist = true,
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

            -- Always ensure Dashboard opens on fresh inject unless explicitly disabled later
            self._config.UI.DashboardOpen = true
            -- Safety: never auto-enable high-risk MonkeyPatch on silent boot unless saved explicitly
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
            MatchSettings = "Modules.Gameplay.MatchSettings",
            PracticeBoundaryWorld = "Modules.Gameplay.PracticeBoundaryWorld",
            TuningScope = "Modules.Gameplay.TuningScope",
            ActorTargeting = "Modules.Items.ActorTargeting",
            BarricadeStrikes = "Modules.Items.BarricadeStrikes",
            NetworkSettings = "Modules.NetworkSettings",
            PlayerSettings = "Modules.PlayerSettings",
            Colors = "Modules.Visual.Colors",

            ClientActorTeams = "Client.Gameplay.ActorTeams",
            ClientBallRenderer = "Client.Gameplay.Ball.Renderer",
            ClientAim = "Client.Gameplay.Actions.Aim",
            ClientChargePathPreview = "Client.Gameplay.Actions.ChargePathPreview",
            ClientDodge = "Client.Gameplay.Actions.Dodge",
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
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.1.0
-- PART 2/4: PHYSICS, THROTTLED ANTI-GK SOLVER, VOLLEY, PASS, TACKLE & GK
-- Requires Part 1/4 loaded in getgenv().LouisHub
--============================================================================
do
    local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
    local LouisHub = GlobalEnv.LouisHub

    if type(LouisHub) ~= "table" or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1]) then
        error("[LouisHub] Part 1/4 must be executed before Part 2/4!", 2)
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
    -- MODULE: Engine/TackleAnalyzer (Dynamic TuningScope Range + Swept CPA)
    --========================================================================
    LouisHub.Define("Engine/TackleAnalyzer", function(Require)
        local Janitor = Require("Core/Janitor")
        local GameModules = Require("Bridge/GameModules")

        local TackleAnalyzer = {}
        TackleAnalyzer.__index = TackleAnalyzer

        function TackleAnalyzer.new(playerBridge, ballBridge, matchBridge)
            return setmetatable({
                _janitor = Janitor.new(),
                _player = playerBridge,
                _ball = ballBridge,
                _match = matchBridge,
                _activeTackles = {},
                _lastThreat = nil,
            }, TackleAnalyzer)
        end

        function TackleAnalyzer:Start()
            self._janitor:Add(self._ball.PresentationEvent:Connect(function(evt)
                if evt.EventType == "TackleStarted" and type(evt.UserId) == "number" then
                    local st = GameModules.Get(GameModules.Paths.SlideTackle)
                    local totalMotion = (st and st.Constants and st.Constants.TotalMotionSeconds) or 1.4
                    local startedAt = evt.StartedAt or self._ball:GetServerTime()
                    self._activeTackles[evt.UserId] = {
                        UserId = evt.UserId,
                        AimDirection = flatUnit(evt.AimDirection, nil),
                        StartedAt = startedAt,
                        DurationSeconds = evt.DurationSeconds or totalMotion,
                        ExpiresAt = os.clock() + totalMotion + 0.2,
                    }
                end
            end))
        end

        function TackleAnalyzer:GetReachLimits()
            local st = GameModules.Get(GameModules.Paths.SlideTackle)
            local minR = (st and st.Constants and st.Constants.TargetReachMinimumStuds) or 4
            local maxR = (st and st.Constants and st.Constants.TargetReachMaximumStuds) or 16
            return minR, maxR
        end

        function TackleAnalyzer:_computeSafeEvadeDirection(myPos, tackleOrigin, tackleDir, actorsSnapshot)
            local perpRight = Vector3.new(-tackleDir.Z, 0, tackleDir.X)
            local perpLeft = -perpRight

            local oppGoals = self._match and self._match:GetOpposingGoalParts() or {}
            local oppGoalPos = oppGoals[1] and oppGoals[1].Position or nil
            local forwardGoalDir = oppGoalPos and flatUnit(oppGoalPos - myPos, nil) or nil

            local relFromLine = flatVec(myPos - tackleOrigin)
            local sideBias = relFromLine:Dot(perpRight)

            local candidates = {
                perpRight,
                perpLeft,
                (perpRight - tackleDir * 0.45).Unit,
                (perpLeft - tackleDir * 0.45).Unit,
                (perpRight + tackleDir * 0.35).Unit,
                (perpLeft + tackleDir * 0.35).Unit,
            }

            local bw = self._ball:GetChargeBoundaryWorld()
            local physics = GameModules.Get(GameModules.Paths.BallPhysics)

            local bestDir = perpRight
            local bestScore = -math.huge

            for _, dir in ipairs(candidates) do
                local score = 0
                local destPos = myPos + dir * 10

                if sideBias >= 0 then
                    score = score + dir:Dot(perpRight) * 5.0
                else
                    score = score + dir:Dot(perpLeft) * 5.0
                end

                local toTackler = flatUnit(tackleOrigin - myPos, tackleDir)
                score = score - math.max(0, dir:Dot(toTackler)) * 4.5

                for _, enemy in ipairs((actorsSnapshot and actorsSnapshot.Enemies) or {}) do
                    if not enemy.IsRagdolled then
                        local d = (flatVec(destPos) - flatVec(enemy.Position)).Magnitude
                        if d < 10 then
                            score = score - (10 - d) * 1.4
                        end
                    end
                end

                if bw and physics and type(physics.IsGroundPositionContained) == "function" then
                    local ok, inside = pcall(physics.IsGroundPositionContained, destPos, 1.5, bw)
                    if ok and not inside then
                        score = score - 25
                    end
                end

                if forwardGoalDir then
                    score = score + dir:Dot(forwardGoalDir) * 2.0
                end

                if score > bestScore then
                    bestScore = score
                    bestDir = dir
                end
            end

            return bestDir
        end

        function TackleAnalyzer:FindIncomingTackleThreat(actorsSnapshot, triggerDistance, onlyFacingMe)
            if not self._ball:IsLocalOwner() then
                self._lastThreat = nil
                return nil
            end
            local root = self._player:GetRoot()
            if not root then
                self._lastThreat = nil
                return nil
            end

            local st = GameModules.Get(GameModules.Paths.SlideTackle)
            local hs = GameModules.Get(GameModules.Paths.HitboxSettings)
            local hitboxDelay = (st and st.Constants and st.Constants.HitboxDelaySeconds) or 0.18
            local hitboxDur = (st and st.Constants and st.Constants.HitboxSeconds) or 0.72
            local tackleHalfWidth = (hs and hs.SlideTackle and hs.SlideTackle.Size and hs.SlideTackle.Size.X * 0.5) or 2.6
            local baseReach = (st and st.Constants and st.Constants.Distance) or 22

            local now = os.clock()
            local serverNow = self._ball:GetServerTime()
            for uid, rec in pairs(self._activeTackles) do
                if now > rec.ExpiresAt then
                    self._activeTackles[uid] = nil
                end
            end

            local myPos = root.Position
            local myVel = self._player:GetFlatVelocity()
            local myFuturePos = myPos + myVel * 0.12
            local maxDist = triggerDistance or 17

            local bestThreat = nil
            local bestPriority = math.huge

            for _, enemy in ipairs((actorsSnapshot and actorsSnapshot.Enemies) or {}) do
                local rec = enemy.UserId and self._activeTackles[enemy.UserId] or nil
                local isSliding = enemy.IsSliding or (rec ~= nil)
                if isSliding and not (enemy.IsRagdolled or enemy.IsStunned) then
                    local delta = flatVec(myPos - enemy.Position)
                    local dist = delta.Magnitude
                    if dist <= maxDist then
                        local elapsed = rec and (serverNow - rec.StartedAt) or (hitboxDelay * 0.6)
                        local inActiveDanger = elapsed <= (hitboxDelay + hitboxDur + 0.08)

                        if inActiveDanger then
                            local tackleDir = (rec and rec.AimDirection)
                                or flatUnit(enemy.Velocity, nil)
                                or (enemy.Root and flatUnit(enemy.Root.CFrame.LookVector, nil))
                                or flatUnit(delta, Vector3.new(0, 0, -1))

                            local dirToMe = dist > 1e-4 and (delta / dist) or tackleDir
                            local facingDot = tackleDir:Dot(dirToMe)

                            local facingOk = (not onlyFacingMe) or (facingDot >= 0.35) or (dist <= 6.5)
                            if facingOk then
                                local dynDist = baseReach
                                if st and type(st.GetDistance) == "function" and enemy.Character then
                                    local okD, dVal = pcall(st.GetDistance, enemy.Character)
                                    if okD and type(dVal) == "number" then
                                        dynDist = dVal
                                    end
                                end
                                if st and type(st.GetStartupDashDistance) == "function" and enemy.Character then
                                    local okS, sVal = pcall(st.GetStartupDashDistance, enemy.Character)
                                    if okS and type(sVal) == "number" then
                                        dynDist = dynDist + sVal
                                    end
                                end

                                local remainingLen = math.clamp(dynDist * (1 - math.max(0, elapsed - hitboxDelay) / math.max(hitboxDur, 0.1)) + 4, 6, dynDist + 6)
                                local segEnd = flatVec(enemy.Position) + tackleDir * remainingLen
                                local cpaNow = segmentPointDistance(flatVec(enemy.Position), segEnd, flatVec(myPos))
                                local cpaFuture = segmentPointDistance(flatVec(enemy.Position), segEnd, flatVec(myFuturePos))
                                local minCpa = math.min(cpaNow, cpaFuture)

                                local corridorMargin = tackleHalfWidth + 2.85
                                if minCpa <= corridorMargin or dist <= 7.5 then
                                    local tooEarlyStartup = (elapsed < hitboxDelay * 0.45) and (dist > 10.5)
                                    if not tooEarlyStartup then
                                        local evadeDir = self:_computeSafeEvadeDirection(myPos, enemy.Position, tackleDir, actorsSnapshot)
                                        local priority = dist + minCpa * 0.6
                                        if priority < bestPriority then
                                            bestPriority = priority
                                            bestThreat = {
                                                Enemy = enemy,
                                                Distance = dist,
                                                CPADistance = minCpa,
                                                TackleDirection = tackleDir,
                                                EvadeDirection = evadeDir,
                                                IsFrontThreat = facingDot >= 0.65,
                                                ElapsedSeconds = elapsed,
                                            }
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end

            self._lastThreat = bestThreat
            return bestThreat
        end

        function TackleAnalyzer:GetLastThreat()
            return self._lastThreat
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

        function TackleAnalyzer:Destroy()
            clearTable(self._activeTackles)
            self._janitor:Destroy()
        end

        return TackleAnalyzer
    end)

    --========================================================================
    -- MODULE: Engine/GoalkeeperAnalyzer (BodyAssist Priority + 8-Way Dive)
    --========================================================================
    LouisHub.Define("Engine/GoalkeeperAnalyzer", function(Require)
        local Janitor = Require("Core/Janitor")
        local GameModules = Require("Bridge/GameModules")

        local GoalkeeperAnalyzer = {}
        GoalkeeperAnalyzer.__index = GoalkeeperAnalyzer

        local DIVE_NAMES = { "F", "RF", "R", "RB", "B", "LB", "L", "LF" }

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

        function GoalkeeperAnalyzer:_solveBestDive(state, boundaryWorld, root, camCF, serverNow, config, incomingThreat)
            local diveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
            local diveAssist = GameModules.Get(GameModules.Paths.GoalkeeperDiveAssist)
            local char = self._player:GetCharacter()
            local fallbackLook = flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, 1))
            local myTeam = self._match:GetLocalTeamName()

            -- Priority 1 (Matches GoalkeeperRole.lua): Locked Striker BodyAssist
            if config.UseVolleyBodyAssist and diveAssist and type(diveAssist.GetLockedStrikerBody) == "function" then
                local okBody, body = pcall(diveAssist.GetLockedStrikerBody, state, root, function(_, actorChar)
                    return self._match:GetActorTeamName(actorChar) ~= myTeam
                end)
                if okBody and body and body.Position then
                    local toStriker = flatVec(body.Position - root.Position)
                    if toStriker.Magnitude > 0.5 and toStriker.Magnitude <= 18 then
                        local bodyAssistData = nil
                        if type(diveAssist.GetBodyAssist) == "function" then
                            local okBA, ba = pcall(diveAssist.GetBodyAssist, root, toStriker.Unit, body)
                            if okBA and type(ba) == "table" then
                                bodyAssistData = ba
                            end
                        end
                        return {
                            DirectionName = "BODY",
                            WorldDirection = toStriker.Unit,
                            MissDistance = toStriker.Magnitude,
                            EffectiveMiss = toStriker.Magnitude * 0.45,
                            OffsetSeconds = 0.16,
                            AssistActive = bodyAssistData ~= nil,
                            AssistData = bodyAssistData,
                            SaveWindowSeconds = 0.7,
                            IsLegalHeight = true,
                            IsReachable = true,
                            NeedsJump = false,
                        }
                    end
                end
            end

            -- Priority 2: 8-Way Flight Intercept + DiveAssist
            if diveMod and diveAssist and type(diveAssist.FindFlightIntercept) == "function" then
                local saveReach = (diveMod.Constants and diveMod.Constants.SaveReachStuds) or 3.5
                local maxSaveHeight = (diveMod.Constants and diveMod.Constants.MaximumSaveHeight) or 9.5
                local saveWindow = (diveMod.Constants and diveMod.Constants.SaveWindowSeconds) or 0.7
                local diveDist = (type(diveMod.GetDistance) == "function" and char and diveMod.GetDistance(char))
                    or (diveMod.Constants and diveMod.Constants.Distance)
                    or 14

                local bestScore = math.huge
                local bestCandidate = nil

                local candidates = {}
                for _, dirName in ipairs(DIVE_NAMES) do
                    local worldDir = diveMod.GetWorldDirectionByName(dirName, camCF, fallbackLook)
                    table.insert(candidates, { Name = dirName, WorldDir = worldDir })
                end
                if incomingThreat and incomingThreat.CrossingPosition then
                    local directDir = flatUnit(incomingThreat.CrossingPosition - root.Position, nil)
                    if directDir then
                        table.insert(candidates, { Name = "DIRECT", WorldDir = directDir })
                    end
                end

                for _, cand in ipairs(candidates) do
                    local ctx = {
                        Distance = diveDist,
                        ElapsedSeconds = 0,
                        WarpedSeconds = 0,
                        TravelScale = 1,
                        GetVerticalOffset = function(t)
                            return diveMod.GetVerticalTravel(t)
                        end,
                    }
                    local okInt, intercept = pcall(
                        diveAssist.FindFlightIntercept,
                        state,
                        boundaryWorld,
                        root.CFrame,
                        cand.WorldDir,
                        serverNow,
                        ctx
                    )

                    if okInt and intercept then
                        local assistData = nil
                        if type(diveAssist.GetAssist) == "function" then
                            local okAs, as = pcall(diveAssist.GetAssist, state, boundaryWorld, root, cand.WorldDir, serverNow)
                            if okAs and type(as) == "table" then
                                assistData = as
                                if type(diveAssist.DropBlockedLaunchYaw) == "function" then
                                    pcall(diveAssist.DropBlockedLaunchYaw, root, cand.WorldDir, assistData)
                                end
                            end
                        end

                        local effMiss = intercept.MissDistance
                        if assistData then
                            effMiss = effMiss * 0.45
                        end

                        local score = effMiss + intercept.OffsetSeconds * 1.2
                        if score < bestScore then
                            bestScore = score
                            bestCandidate = {
                                DirectionName = cand.Name,
                                WorldDirection = cand.WorldDir,
                                MissDistance = intercept.MissDistance,
                                EffectiveMiss = effMiss,
                                OffsetSeconds = intercept.OffsetSeconds,
                                AssistActive = assistData ~= nil,
                                AssistData = assistData,
                                SaveWindowSeconds = saveWindow,
                                IsLegalHeight = true,
                                IsReachable = effMiss <= (config.MaxDiveMissStuds or 13),
                                NeedsJump = false,
                            }
                        end
                    end
                end

                if not bestCandidate and incomingThreat then
                    local crossYDelta = incomingThreat.CrossingPosition.Y - root.Position.Y
                    local toCross = flatVec(incomingThreat.CrossingPosition - root.Position)
                    local worldDir = toCross.Magnitude > 0.1 and toCross.Unit or fallbackLook
                    bestCandidate = {
                        DirectionName = "HIGH",
                        WorldDirection = worldDir,
                        MissDistance = toCross.Magnitude,
                        EffectiveMiss = toCross.Magnitude,
                        OffsetSeconds = incomingThreat.ETA,
                        AssistActive = false,
                        SaveWindowSeconds = saveWindow,
                        IsLegalHeight = false,
                        IsReachable = toCross.Magnitude <= 12,
                        NeedsJump = (crossYDelta > maxSaveHeight) and (crossYDelta <= 13.0),
                    }
                elseif bestCandidate and incomingThreat and not bestCandidate.AssistActive then
                    local t = bestCandidate.OffsetSeconds
                    local diveLift = diveMod.GetVerticalTravel(t)
                    local crossYDelta = incomingThreat.CrossingPosition.Y - (root.Position.Y + diveLift)
                    if crossYDelta > maxSaveHeight and bestCandidate.MissDistance > (saveReach + 3.5) then
                        bestCandidate.IsLegalHeight = false
                        bestCandidate.NeedsJump = (incomingThreat.CrossingPosition.Y - root.Position.Y) <= 13.0
                    end
                end

                if bestCandidate then
                    return bestCandidate
                end
            end

            -- Geometric fallback
            if incomingThreat then
                local toCross = flatVec(incomingThreat.CrossingPosition - root.Position)
                local worldDir = toCross.Magnitude > 0.1 and toCross.Unit or fallbackLook
                local relForward = worldDir:Dot(flatUnit(camCF.LookVector, fallbackLook))
                local relRight = worldDir:Dot(flatUnit(camCF.RightVector, Vector3.new(1, 0, 0)))
                local aimFacing = GameModules.Get(GameModules.Paths.AimFacing)
                local dirName = (aimFacing and aimFacing.GetDirectionName) and aimFacing.GetDirectionName(relForward, relRight) or "F"
                local crossY = incomingThreat.CrossingPosition.Y - root.Position.Y
                return {
                    DirectionName = dirName,
                    WorldDirection = worldDir,
                    MissDistance = toCross.Magnitude,
                    EffectiveMiss = toCross.Magnitude,
                    OffsetSeconds = incomingThreat.ETA,
                    AssistActive = false,
                    SaveWindowSeconds = 0.7,
                    IsLegalHeight = crossY <= 10.5,
                    IsReachable = toCross.Magnitude <= 18,
                    NeedsJump = crossY > 10.5 and crossY <= 13.5,
                }
            end

            return nil
        end

        function GoalkeeperAnalyzer:Evaluate(config)
            if not self._match:IsGoalkeeper() then
                self._ownedSince = nil
                self._lastAnalysis = nil
                return nil
            end

            local root = self._player:GetRoot()
            local char = self._player:GetCharacter()
            local defendedGoal = self._match:GetDefendedGoalPart()
            if not (root and char and defendedGoal) then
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
            local diveAdvice = nil

            local state = ballSnap.State
            local myTeam = self._match:GetLocalTeamName()
            local isLiveBall = state
                and not ballSnap.IsLocalOwner
                and (state.Mode == "Airborne" or state.Mode == "Rolling")
                and (ballSnap.Speed >= (config.DiveReactionMinSpeed or 12))

            if isLiveBall and boundaryWorld then
                local isEnemyKick = (not myTeam) or (state.LastKickerTeamName ~= myTeam) or self._match:AreOwnGoalsEnabled()
                if isEnemyKick then
                    local crossPos, crossTime = self._predictor:GetGoalCrossing(state, boundaryWorld, defendedGoal, ballSnap.ServerTime, 2.5)
                    if crossPos then
                        local eta = math.max(0, (crossTime or ballSnap.ServerTime) - ballSnap.ServerTime)
                        incomingThreat = {
                            CrossingPosition = crossPos,
                            ETA = eta,
                            Speed = ballSnap.Speed,
                        }
                    end

                    if incomingThreat or (state.VolleyUserId and config.UseVolleyBodyAssist) then
                        local cam = workspace.CurrentCamera
                        local camCF = cam and cam.CFrame or root.CFrame
                        diveAdvice = self:_solveBestDive(state, boundaryWorld, root, camCF, ballSnap.ServerTime, config, incomingThreat)
                    end
                end
            end

            local shouldAutoDive = false
            if incomingThreat and diveAdvice and diveAdvice.IsReachable then
                local maxWindow = math.min(config.OptimalDiveWindowMax or 0.52, (diveAdvice.SaveWindowSeconds or 0.7) - 0.05)
                local interceptT = diveAdvice.OffsetSeconds or incomingThreat.ETA
                if interceptT >= 0.02 and interceptT <= maxWindow then
                    shouldAutoDive = true
                end
            end

            local result = {
                DefendedGoal = defendedGoal,
                OwnedElapsed = ownedElapsed,
                ForcedClearMax = forcedClearMax,
                BestPassOut = bestPassOut,
                PreShotThreat = preShotThreat,
                IncomingThreat = incomingThreat,
                DiveAdvice = diveAdvice,
                ShouldAutoDive = shouldAutoDive,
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
    -- BOOTSTRAP PART 2
    --========================================================================
    local ctx = LouisHub.Context
    local PhysicsPredictorClass = LouisHub.Require("Engine/PhysicsPredictor")
    local GoalTargetSolverClass = LouisHub.Require("Engine/GoalTargetSolver")
    local VolleyAnalyzerClass = LouisHub.Require("Engine/VolleyAnalyzer")
    local PassLaneAnalyzerClass = LouisHub.Require("Engine/PassLaneAnalyzer")
    local TackleAnalyzerClass = LouisHub.Require("Engine/TackleAnalyzer")
    local GoalkeeperAnalyzerClass = LouisHub.Require("Engine/GoalkeeperAnalyzer")

    local physicsPredictor = PhysicsPredictorClass.new(ctx.Ball, ctx.Match)
    local goalTargetSolver = GoalTargetSolverClass.new(ctx.Match, ctx.Ball, ctx.Player, physicsPredictor)
    local volleyAnalyzer = VolleyAnalyzerClass.new(ctx.Ball, ctx.Player, ctx.Match)
    local passLaneAnalyzer = PassLaneAnalyzerClass.new(ctx.Player, ctx.Match, goalTargetSolver)
    local tackleAnalyzer = TackleAnalyzerClass.new(ctx.Player, ctx.Ball, ctx.Match)
    local goalkeeperAnalyzer = GoalkeeperAnalyzerClass.new(ctx.Match, ctx.Ball, ctx.Player, physicsPredictor)

    tackleAnalyzer:Start()
    goalkeeperAnalyzer:Start()

    ctx.Engines = {
        Physics = physicsPredictor,
        GoalSolver = goalTargetSolver,
        Volley = volleyAnalyzer,
        PassLane = passLaneAnalyzer,
        Tackle = tackleAnalyzer,
        Goalkeeper = goalkeeperAnalyzer,
    }

    LouisHub.OnDestroy(function()
        pcall(function() tackleAnalyzer:Destroy() end)
        pcall(function() goalkeeperAnalyzer:Destroy() end)
    end)

    LouisHub.PartLoaded[2] = true
    print(string.format("[LouisHub v%s] Part 2/4 initialized (Throttled Anti-GK Solver, Dynamic Tackle, BodyAssist GK ready)", LouisHub.Version))
end

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.1.0
-- PART 3/4: AUTOMATION CONTROLLERS, MONKEY PATCH ENGINE & 2D/3D VISUALS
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
    local CoreGuiDirect = LouisHub.SafeService("CoreGui", true)
    local CoreGuiCloned = LouisHub.SafeService("CoreGui")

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

        -- 1. Try gethui() first (best on Arceus X / Delta / Codex / PC)
        if type(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and tryParent(hui) then
                parented = true
            end
        end

        -- 2. Try direct CoreGui (avoids cloneref parenting bugs on some mobile executors)
        if not parented and tryParent(CoreGuiDirect) then
            parented = true
        end

        -- 3. Try cloned CoreGui
        if not parented and tryParent(CoreGuiCloned) then
            parented = true
        end

        -- 4. Fallback to PlayerGui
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

                -- Scoped override state (only active during auto-action window)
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

            -- 1. Shot Reticle AimRay Override (Scoped)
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

            -- 2. ShotAimAssist Suppression (Scoped)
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

            -- 3. Curve & Spin Injection (Scoped)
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

            -- 4. Dodge Evade Direction Override (Scoped)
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

            -- 5. Goalkeeper 8-Way Dive Direction Override (Scoped)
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

        --====================================================================
        -- TRUE GLOBAL MONKEY PATCH MODE (Default OFF, High-Risk Warning)
        -- Patches live module functions globally even for manual actions.
        --====================================================================
        function ActionDispatcher:ApplyMonkeyPatches()
            if not self._hookGuard then
                return
            end

            -- MP 1: Persistent Anti-GK Aim Assist Redirect for MANUAL Shots
            local shotAssistMod = GameModules.Get(GameModules.Paths.ShotAimAssist)
            if shotAssistMod then
                self._hookGuard:WrapTagged("MonkeyPatch", shotAssistMod, "GetAssistedDirection", function(origFn, guard)
                    return function(aimRay, startPos, launchVel, spin, boundaryWorld, goalParts, strengthScale, userId)
                        if guard:IsMonkeyPatchEnabled() and not self._isShootingSequence then
                            local lp = self._player:GetLocalPlayer()
                            if lp and userId == lp.UserId and not self._match:IsGoalkeeper() then
                                local sol = self._engines and self._engines.GoalSolver and self._engines.GoalSolver:GetLastSolution()
                                if sol and sol.TargetPosition and sol.Zone and sol.Zone.InRange and not sol.Blocked then
                                    local aimOrigin = (type(aimRay) == "table" and aimRay.Origin) or startPos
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

            -- MP 2: Persistent Auto-Curve Injection for MANUAL Shots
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

            -- MP 3: Persistent Smart Evade Steering on MANUAL Dodge
            local dodgeMod = GameModules.Get(GameModules.Paths.Dodge)
            if dodgeMod then
                self._hookGuard:WrapTagged("MonkeyPatch", dodgeMod, "GetDashDirection", function(origFn, guard)
                    return function(char, fallback)
                        if guard:IsMonkeyPatchEnabled() and os.clock() > self._activeDodgeUntil then
                            if char == nil or char == self._player:GetCharacter() then
                                local threat = self._engines and self._engines.Tackle and self._engines.Tackle:GetLastThreat()
                                if threat and threat.EvadeDirection then
                                    return threat.EvadeDirection
                                end
                            end
                        end
                        return origFn(char, fallback)
                    end
                end)
            end

            -- MP 4: Persistent Smart Dive Direction on MANUAL Goalkeeper Dive
            local gkDiveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
            local actionMotion = GameModules.Get(GameModules.Paths.ActionMotion)
            if gkDiveMod then
                self._hookGuard:WrapTagged("MonkeyPatch", gkDiveMod, "GetDirectionChoice", function(origFn, guard)
                    return function(moveCmd, basisCF, fallbackLook)
                        if guard:IsMonkeyPatchEnabled() and not self._activeGkDiveWorldDir then
                            local analysis = self._engines and self._engines.Goalkeeper and self._engines.Goalkeeper:GetLastAnalysis()
                            local advice = analysis and analysis.DiveAdvice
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

        function ActionDispatcher:TriggerDribble(evadeDirection)
            if not self:CanAttempt("Dodge", 0.25) then
                return false
            end
            if not self._ball:IsLocalOwner() then
                return false
            end
            if not self._player:IsLanded() or self._player:IsRagdolled() or self._player:HasDodgeBlock() then
                return false
            end

            local dodgeMod = GameModules.Get(GameModules.Paths.Dodge)
            local activeSecs = (dodgeMod and dodgeMod.Constants and dodgeMod.Constants.ActiveSeconds) or 0.35
            local dodgeCost = (dodgeMod and dodgeMod.Constants and dodgeMod.Constants.StaminaCost) or 0.15
            if self._player:GetStamina() < dodgeCost * 0.5 then
                return false
            end

            local dir = flatUnit(evadeDirection, nil)
            if dir then
                self._activeDodgeDir = dir
                self._activeDodgeUntil = os.clock() + activeSecs + 0.08
                if not (self._hookGuard and self._hookGuard:IsBypassEnabled()) then
                    local cc = GameModules.Get(GameModules.Paths.CharacterControllers)
                    local char = self._player:GetCharacter()
                    if cc and char and type(cc.SetMoveCommand) == "function" then
                        pcall(cc.SetMoveCommand, char, dir)
                    end
                end
            end

            local clientDodge = GameModules.Get(GameModules.Paths.ClientDodge)
            if clientDodge and type(clientDodge.HandleInputBegan) == "function" then
                local inp = self:CreateActionInput("Dribble")
                local ok, handled = pcall(clientDodge.HandleInputBegan, inp, false)
                if ok and handled then
                    return true
                end
            end

            self._activeDodgeDir = nil
            self._activeDodgeUntil = 0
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

        -- Upgraded 2-Phase RainbowFlick (Matches Gameplay.lua v_u_295 + v_u_66)
        function ActionDispatcher:TriggerRainbowFlick()
            if not self:CanAttempt("RainbowFlick", 0.45) then
                return false
            end
            if not self._player:CanUseRainbowFlick() then
                return false
            end

            local controls = GameModules.Get(GameModules.Paths.Controls)
            local vim = LouisHub.SafeService("VirtualInputManager")

            -- Desktop keybind path via VirtualInputManager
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

            -- Exact 2-phase protocol fallback (works on Mobile Arceus X & PC)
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

        function ActionDispatcher:ExecuteGoalkeeperDive(worldDirection)
            if not self:CanAttempt("GoalkeeperDive", 0.25) then
                return false
            end
            if not self._match:IsGoalkeeper() or self._ball:IsLocalOwner() then
                return false
            end
            if self._player:IsRagdolled() then
                return false
            end

            local gkRole = GameModules.Get(GameModules.Paths.ClientGoalkeeperRole)
            if not (gkRole and type(gkRole.Dive) == "function") then
                return false
            end
            if type(gkRole.IsForcedClearActive) == "function" then
                local okFC, activeFC = pcall(gkRole.IsForcedClearActive)
                if okFC and activeFC then
                    return false
                end
            end

            local bypassOn = self._hookGuard and self._hookGuard:IsBypassEnabled()
            if bypassOn and typeof(worldDirection) == "Vector3" and worldDirection.Magnitude > 1e-4 then
                self._activeGkDiveWorldDir = worldDirection
                local ok, res = pcall(gkRole.Dive)
                self._activeGkDiveWorldDir = nil
                return ok and res == true
            end

            if typeof(worldDirection) == "Vector3" and worldDirection.Magnitude > 1e-4 then
                local cam = workspace.CurrentCamera
                if cam then
                    local camPos = cam.CFrame.Position
                    local flatDir = flatUnit(worldDirection, cam.CFrame.LookVector)
                    local targetLook = Vector3.new(flatDir.X, cam.CFrame.LookVector.Y * 0.2, flatDir.Z).Unit
                    cam.CFrame = CFrame.lookAt(camPos, camPos + targetLook * 15)
                end
            end

            local ok, res = pcall(gkRole.Dive)
            return ok and res == true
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
    -- MODULE: Automation/StrikerController
    --========================================================================
    LouisHub.Define("Automation/StrikerController", function(Require)
        local StrikerController = {}
        StrikerController.__index = StrikerController

        function StrikerController.new(store, matchBridge, ballBridge, playerBridge, engines, dispatcher)
            return setmetatable({
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _dispatcher = dispatcher,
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

            -- 1. Swept-Corridor Counter-Tackle Auto Dribble
            if cfg.AutoDribble and ballSnap.IsLocalOwner then
                local threat = self._engines.Tackle:FindIncomingTackleThreat(
                    actorsSnapshot,
                    cfg.DribbleTriggerDistance or 17,
                    cfg.DribbleOnlyFacingMe ~= false
                )
                if threat then
                    if self._dispatcher:TriggerDribble(threat.EvadeDirection) then
                        self._flickComboActive = false
                        self._lastStatus = string.format("Evade Dodge! (%.1fst)", threat.Distance)
                        return
                    elseif cfg.FlickFallbackOnTackle and threat.IsFrontThreat and self._player:CanUseRainbowFlick() then
                        if self:TriggerFlickCombo() then
                            self._lastStatus = "Flick Evade!"
                            return
                        end
                    end
                end
            else
                self._engines.Tackle:FindIncomingTackleThreat(actorsSnapshot, 0, true)
            end

            -- 2. Pass Lane Radar
            if cfg.PassLaneRadar and ballSnap.IsLocalOwner then
                self._engines.PassLane:Evaluate(actorsSnapshot)
            end

            -- 3. Throttled Goal Solver (Runs full calibration only when carrying/monkey-patch/shooting)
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

            -- 4. Active Flick -> Jump -> Bicycle/Volley Combo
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

            -- 5. Auto Volley / Auto Bicycle / Auto Headbutt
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

            -- 6. Auto Shoot (When Carrying Ball)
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
            else
                self._lastStatus = "Idle"
            end
        end

        return StrikerController
    end)

    --========================================================================
    -- MODULE: Automation/GoalkeeperController
    --========================================================================
    LouisHub.Define("Automation/GoalkeeperController", function()
        local GoalkeeperController = {}
        GoalkeeperController.__index = GoalkeeperController

        function GoalkeeperController.new(store, matchBridge, ballBridge, playerBridge, engines, dispatcher)
            return setmetatable({
                _store = store,
                _match = matchBridge,
                _ball = ballBridge,
                _player = playerBridge,
                _engines = engines,
                _dispatcher = dispatcher,
                _lastStatus = "Idle",
            }, GoalkeeperController)
        end

        function GoalkeeperController:TriggerSmartDive()
            if not self._match:IsGoalkeeper() then
                return false
            end
            local analysis = self._engines.Goalkeeper:GetLastAnalysis()
            if analysis and analysis.DiveAdvice then
                if analysis.DiveAdvice.NeedsJump and self._store:Get("Goalkeeper.AutoJumpHighBall") then
                    if self._dispatcher:TriggerJump() then
                        self._lastStatus = "SmartDive: JumpCatch"
                        return true
                    end
                end
                if self._dispatcher:ExecuteGoalkeeperDive(analysis.DiveAdvice.WorldDirection) then
                    self._lastStatus = "SmartDive: " .. tostring(analysis.DiveAdvice.DirectionName)
                    return true
                end
            end
            return self._dispatcher:ExecuteGoalkeeperDive(nil)
        end

        function GoalkeeperController:GetStatus()
            return self._lastStatus
        end

        function GoalkeeperController:Step()
            if not self._match:IsGoalkeeper() then
                self._lastStatus = "Outfield"
                return
            end

            local cfg = self._store:Get("Goalkeeper")
            local analysis = self._engines.Goalkeeper:Evaluate(cfg)
            if not analysis then
                self._lastStatus = "Waiting"
                return
            end

            if self._ball:IsLocalOwner() then
                local rem = math.max(0, (analysis.ForcedClearMax or 5) - (analysis.OwnedElapsed or 0))
                self._lastStatus = string.format("ClearTimer: %.1fs", rem)
                return
            end

            local volleyUserId = self._ball:GetVolleyLockUserId()
            if self._player:HasGoalkeeperDiveBlock(volleyUserId) then
                self._lastStatus = "Dive Locked"
                return
            end

            local threat = analysis.IncomingThreat
            local advice = analysis.DiveAdvice

            if cfg.AutoDive and analysis.ShouldAutoDive and advice and not self._player:IsRagdolled() and not self._player:IsChargingKickOrPass() then
                if advice.NeedsJump and cfg.AutoJumpHighBall then
                    if self._dispatcher:TriggerJump() then
                        self._lastStatus = "AutoSave: Jump"
                        return
                    end
                elseif advice.IsLegalHeight and advice.IsReachable then
                    if self._dispatcher:ExecuteGoalkeeperDive(advice.WorldDirection) then
                        self._lastStatus = string.format("AutoDive %s (%.2fs)", tostring(advice.DirectionName), advice.OffsetSeconds or 0)
                        return
                    end
                end
            end

            if threat and advice then
                local tag = advice.AssistActive and "ASSIST" or "RAW"
                self._lastStatus = string.format("In %.2fs | %s (%s)", advice.OffsetSeconds or threat.ETA, tostring(advice.DirectionName), tag)
            elseif analysis.PreShotThreat then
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
            gkBanner.Size = UDim2.fromOffset(290, 32)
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
                if analysis and analysis.IncomingThreat and analysis.DiveAdvice then
                    local adv = analysis.DiveAdvice
                    local tag = adv.NeedsJump and "JUMP" or ("DIVE " .. tostring(adv.DirectionName))
                    local assistTag = adv.AssistActive and "ASSIST LOCK" or (adv.IsLegalHeight and "LEGAL SAVE" or "HIGH BALL")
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
    local StrikerControllerClass = LouisHub.Require("Automation/StrikerController")
    local GoalkeeperControllerClass = LouisHub.Require("Automation/GoalkeeperController")
    local TrajectoryOverlay3DClass = LouisHub.Require("Visuals/TrajectoryOverlay3D")
    local WorldIndicatorsClass = LouisHub.Require("Visuals/WorldIndicators")
    local PitchRadar2DClass = LouisHub.Require("Visuals/PitchRadar2D")

    local actionDispatcher = ActionDispatcherClass.new(ctx.Store, ctx.HookGuard, ctx.Player, ctx.Ball, ctx.Match, ctx.Engines)
    local sprintController = SprintControllerClass.new(ctx.Store, ctx.Player, ctx.Match)
    local strikerController = StrikerControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, actionDispatcher)
    local goalkeeperController = GoalkeeperControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, actionDispatcher)

    local trajectoryOverlay3D = TrajectoryOverlay3DClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines)
    local worldIndicators = WorldIndicatorsClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)
    local pitchRadar2D = PitchRadar2DClass.new(ctx.Store, ctx.Locale, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)

    ctx.Automation = {
        Dispatcher = actionDispatcher,
        Sprint = sprintController,
        Striker = strikerController,
        Goalkeeper = goalkeeperController,
    }

    ctx.Visuals = {
        Trajectory3D = trajectoryOverlay3D,
        Indicators = worldIndicators,
        Radar2D = pitchRadar2D,
    }

    local latestActorsSnapshot = { Teammates = {}, Enemies = {}, EnemyGoalkeeper = nil }

    ctx.Scheduler:AddHeartbeat("LouisHub_Automation", 0, function()
        latestActorsSnapshot = ctx.Player:GetAllActorsSnapshot()
        sprintController:Step()
        if ctx.Match:IsGoalkeeper() then
            goalkeeperController:Step()
        else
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
    print(string.format("[LouisHub v%s] Part 3/4 initialized (Scoped: %s | MonkeyPatch: %s | RootGui Parent: %s)",
        LouisHub.Version,
        tostring(ctx.Store:Get("Meta.BypassMode")),
        tostring(ctx.Store:Get("Meta.MonkeyPatchMode")),
        tostring(rootGui and rootGui.Parent and rootGui.Parent.Name or "NIL")
    ))
end

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE v2.1.0
-- PART 4/4: BILINGUAL DASHBOARD, MONKEY PATCH WARNING, QUICK HUD & CONFIG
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

    -- Safe translation helper (delegates to Core/Locale from Part 1/4)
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
    -- MODULE: UI/Components (Bilingual Live-Updating Controls)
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

        function Components.MakeDraggable(dragHandle, moveTarget, janitor, isLockedFn, onMoved, onTapped)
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

        function Components.Slider(parent, store, janitor, locale, scrollFrame, labelKey, configPath, minVal, maxVal, stepVal, suffix, order)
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

            -- 0. Persistent Floating Toggle Button (Dot: Green=Scoped, Red=MonkeyPatch, Yellow=Fallback)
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
            self:_makeQuickToggle(gkRow, "Q_THREAT", "Goalkeeper.PreShotThreatAlert", 3, self._gkToggles)
            self:_makeQuickToggle(gkRow, "Q_ADVISOR", "Goalkeeper.DiveAdvisor", 4, self._gkToggles)
            self:_makeQuickToggle(gkRow, "Q_CLEAR", "Goalkeeper.ClearGuard", 5, self._gkToggles)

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
                "LOUIS v2 [%s] • %.0f st/s • Stam %d%% • %s",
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
    -- MODULE: UI/Dashboard (Bilingual + Mobile Scroll Fix + MonkeyPatch UI)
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
            }, Dashboard)
            self:_build()
            return self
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

            -- Explicit CanvasSize sync fallback for executors where AutomaticCanvasSize lags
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

            Components.MakeDraggable(header, win, self._janitor)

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
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_ANTIGK_MARGIN", "Striker.AntiGKMinMarginStuds", 2.0, 12.0, 0.5, " st", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_LOCK_AIM", "Striker.LockAimDuringShot", nextOrder(), "SUB_LOCK_AIM")
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_RANGE_MODE", "Striker.RangeMode", { "Smart", "Custom" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MIN_SHOOT", "Striker.MinShootDistance", 0, 50, 1, " st", nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MAX_SHOOT", "Striker.MaxShootDistance", 20, 100, 1, " st", nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_QUICKSNAP", "Striker.QuickSnapDistance", 5, 25, 1, " st", nextOrder())
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_POWER_MODE", "Striker.PowerMode", { "Adaptive", "Full", "Manual" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_MANUAL_POWER", "Striker.ManualPowerPercent", 30, 100, 1, "%", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_CURVE", "Striker.AutoCurveBypass", nextOrder(), "SUB_AUTO_CURVE")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ANTI_BLOCK", "Striker.AntiBlockGate", nextOrder(), "SUB_ANTI_BLOCK")

            Components.SectionHeader(pStriker, store, self._janitor, locale, "SEC_VOLLEY", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_VOLLEY", "Striker.AutoVolley", nextOrder(), "SUB_AUTO_VOLLEY")
            Components.Selector(pStriker, store, self._janitor, locale, "LBL_VOLLEY_PLACE", "Striker.VolleyPlacement", { "AntiGK", "SmartCorner", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "CenterLow" }, nextOrder())
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_VOLLEY_DIST", "Striker.VolleyMaxDistance", 20, 100, 1, " st", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ALLOW_BICYCLE", "Striker.AllowBicycleShot", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_JUMP_BIKE", "Striker.AutoJumpForBicycle", nextOrder(), "SUB_AUTO_JUMP_BIKE")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ALLOW_HEADBUTT", "Striker.AllowHeadbutt", nextOrder())

            Components.SectionHeader(pStriker, store, self._janitor, locale, "SEC_DRIBBLE", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_AUTO_DRIBBLE", "Striker.AutoDribble", nextOrder(), "SUB_AUTO_DRIBBLE")
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_DRIBBLE_RANGE", "Striker.DribbleTriggerDistance", 8, 28, 1, " st", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_ONLY_FACING", "Striker.DribbleOnlyFacingMe", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_FLICK_FALLBACK", "Striker.FlickFallbackOnTackle", nextOrder(), "SUB_FLICK_FALLBACK")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_PASS_RADAR", "Striker.PassLaneRadar", nextOrder(), "SUB_PASS_RADAR")
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_CURVE_GUIDE", "Striker.CurveGuide", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_STAMINA_GUARD", "Striker.StaminaGuard", nextOrder(), "SUB_STAMINA_GUARD")
            Components.Slider(pStriker, store, self._janitor, locale, pStriker, "LBL_STAMINA_FLOOR", "Striker.StaminaFloorPercent", 3, 35, 1, "%", nextOrder())
            Components.Toggle(pStriker, store, self._janitor, locale, "LBL_TACKLE_RING", "Striker.TackleReachRing", nextOrder())

            --================================================================
            -- TAB 2: GOALKEEPER
            --================================================================
            local pGk = self:_createPage(content, "GOALKEEPER")
            o = 1
            Components.SectionHeader(pGk, store, self._janitor, locale, "SEC_GK_SAVE", nextOrder())
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_PRESHOT_ALERT", "Goalkeeper.PreShotThreatAlert", nextOrder(), "SUB_PRESHOT_ALERT")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_DIVE_ADVISOR", "Goalkeeper.DiveAdvisor", nextOrder(), "SUB_DIVE_ADVISOR")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_AUTO_DIVE", "Goalkeeper.AutoDive", nextOrder(), "SUB_AUTO_DIVE")
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_AUTO_JUMP_HIGH", "Goalkeeper.AutoJumpHighBall", nextOrder())
            Components.Toggle(pGk, store, self._janitor, locale, "LBL_VOLLEY_BODY_ASSIST", "Goalkeeper.UseVolleyBodyAssist", nextOrder(), "SUB_VOLLEY_BODY_ASSIST")
            Components.Slider(pGk, store, self._janitor, locale, pGk, "LBL_MIN_BALL_SPEED", "Goalkeeper.DiveReactionMinSpeed", 10, 60, 1, " st/s", nextOrder())
            Components.Slider(pGk, store, self._janitor, locale, pGk, "LBL_MAX_DIVE_MISS", "Goalkeeper.MaxDiveMissStuds", 4, 24, 1, " st", nextOrder())
            Components.Slider(pGk, store, self._janitor, locale, pGk, "LBL_MAX_DIVE_WINDOW", "Goalkeeper.OptimalDiveWindowMax", 0.20, 0.70, 0.02, " s", nextOrder())

            Components.SectionHeader(pGk, store, self._janitor, locale, "SEC_GK_DIST", nextOrder())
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
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_RADAR_SIZE", "Visuals.RadarSize", 120, 250, 4, " px", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_RADAR_OPACITY", "Visuals.RadarOpacity", 0.3, 1.0, 0.05, "", nextOrder())

            Components.SectionHeader(pVis, store, self._janitor, locale, "SEC_TRAJ3D", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_TRAJ_3D", "Visuals.Trajectory3DEnabled", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_MAX_BOUNCE", "Visuals.TrajectoryMaxBounces", 0, 3, 1, "", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_REBOUND_MARKER", "Visuals.ShowReboundMarker", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_GOAL_MARKER", "Visuals.ShowGoalTargetMarker", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_DEBUG_OVERLAYS", "Visuals.ShowDebugOverlays", nextOrder())

            Components.SectionHeader(pVis, store, self._janitor, locale, "SEC_HUD_LAYOUT", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_FLOAT", "UI.ShowFloatingButton", nextOrder(), "SUB_SHOW_FLOAT")
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_QUICKBAR", "UI.ShowQuickBar", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_SHOW_TELEMETRY", "UI.ShowTelemetryStrip", nextOrder())
            Components.Toggle(pVis, store, self._janitor, locale, "LBL_LOCK_HUD", "UI.HudLocked", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_DASH_SCALE", "UI.HudScale", 0.7, 1.35, 0.05, "x", nextOrder())
            Components.Slider(pVis, store, self._janitor, locale, pVis, "LBL_DASH_OPACITY", "UI.HudOpacity", 0.5, 1.0, 0.02, "", nextOrder())

            --================================================================
            -- TAB 4: CONFIG, MONKEY PATCH & LANGUAGE
            --================================================================
            local pCfg = self:_createPage(content, "CONFIG")
            o = 1
            Components.SectionHeader(pCfg, store, self._janitor, locale, "SEC_TELEMETRY", nextOrder())

            local telBox = Instance.new("Frame")
            telBox.LayoutOrder = nextOrder()
            telBox.Size = UDim2.new(1, 0, 0, 82)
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
            profInput.PlaceholderText = "Profile Name (e.g. Default)"
            profInput.Text = tostring(store:Get("Meta.ActiveProfile") or "Default")
            profInput.Parent = profBox
            Components.Round(profInput, 6)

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

            self._telemetryCardLbl.Text = string.format(
                "Role: %s  |  Team: %s  |  Save: %s\nEngine: %s  |  Ball: %s (%.1f st/s)\nShot Target: %s\nHeartbeat: %.2f ms  |  Render: %.2f ms",
                role,
                tostring(self._ctx.Match:GetLocalTeamName() or "None"),
                fileMode,
                engineTxt,
                tostring(ballSnap.Mode),
                ballSnap.Speed or 0,
                zoneTxt,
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
