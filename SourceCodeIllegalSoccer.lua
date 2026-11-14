--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE
-- PART 1: EXECUTOR RUNTIME, CORE ENGINE & READ-ONLY GAME BRIDGE
-- Compatible with Mobile & PC Executors (Zero Studio Dependency, Zero Monkey-Patching)
--============================================================================

local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G

if type(GlobalEnv.LouisHub) == "table" and type(GlobalEnv.LouisHub.Destroy) == "function" then
    pcall(GlobalEnv.LouisHub.Destroy)
end

local function safeService(name)
    local ok, service = pcall(function()
        return game:GetService(name)
    end)
    if not ok or not service then
        return nil
    end
    if type(cloneref) == "function" then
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

--============================================================================
-- VIRTUAL MODULE REGISTRY (EXECUTOR-SAFE)
--============================================================================
local LouisHub = {
    Name = "Louis Hub",
    GameName = "Illegal Soccer",
    Version = "1.0.0",
    PartLoaded = { [1] = true },
    _factories = {},
    _cache = {},
    _cleanupCallbacks = {},
    _destroyed = false,
}

GlobalEnv.LouisHub = LouisHub

function LouisHub.SafeService(name)
    return safeService(name)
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

--============================================================================
-- MODULE: Core/Janitor
--============================================================================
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

--============================================================================
-- MODULE: Core/Signal
--============================================================================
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

--============================================================================
-- MODULE: Core/Scheduler
--============================================================================
LouisHub.Define("Core/Scheduler", function(Require)
    local Janitor = Require("Core/Janitor")
    local Scheduler = {}
    Scheduler.__index = Scheduler

    function Scheduler.new(hubName)
        local self = setmetatable({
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
        return self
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

--============================================================================
-- MODULE: Core/Store (Reactive State + Executor JSON Config Save/Load)
--============================================================================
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
        },
        UI = {
            DashboardOpen = false,
            HudLocked = false,
            HudScale = 1.0,
            HudOpacity = 0.92,
            ShowQuickBar = true,
            ShowTelemetryStrip = true,
            ToggleKey = "RightShift",
            QuickBarOffset = { X = 0.5, Y = 0.80 },
            TelemetryOffset = { X = 0.5, Y = 0.08 },
        },
        Striker = {
            -- Shoot & Goal Placement
            AutoShoot = false,
            ShotMode = "SmartAuto", -- "Direct" | "FlickBicycle" | "SmartAuto"
            RangeMode = "Smart", -- "Smart" | "Custom"
            MinShootDistance = 18,
            MaxShootDistance = 65,
            HardCapDistance = 100,
            QuickSnapDistance = 16,
            ShotPlacement = "SmartCorner", -- "SmartCorner" | "TopLeft" | "TopRight" | "BottomLeft" | "BottomRight" | "CenterLow"
            PowerMode = "Adaptive", -- "Adaptive" | "Full" | "Manual"
            ManualPowerPercent = 95,
            AutoCurveBypass = true,
            AntiBlockGate = true,

            -- Volley / Bicycle / Headbutt
            AutoVolley = false,
            VolleyMaxDistance = 85,
            AllowBicycleShot = true,
            AutoJumpForBicycle = true,
            AllowHeadbutt = true,
            VolleyPlacement = "SmartCorner",

            -- Flick Combo & Counter Dribble
            FlickComboKey = "F",
            AutoDribble = false,
            DribbleTriggerDistance = 18,
            DribbleOnlyFacingMe = true,

            -- Pass & Movement Assists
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
            DiveReactionMinSpeed = 24,
            MaxDiveMissStuds = 12,
            ClearGuard = true,
            GKZoneBadge = true,
        },
        Visuals = {
            Radar2DEnabled = true,
            RadarSize = 168,
            RadarOpacity = 0.85,
            Trajectory3DEnabled = true,
            TrajectoryMaxBounces = 2,
            ShowReboundMarker = true,
            ShowGoalTargetMarker = true,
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

        if path ~= "UI.DashboardOpen" then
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
        self._config = deepCopy(DEFAULT_CONFIG)
        self._config.Meta.ActiveProfile = activeProfile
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

--============================================================================
-- MODULE: Bridge/GameModules (Safe Read-Only Lazy Resolver)
--============================================================================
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

    -- Predefined canonical paths extracted from Illegal Soccer
    GameModules.Paths = {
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
        Shoot = "Modules.Actions.Shoot",
        ShotAimAssist = "Modules.Actions.ShotAimAssist",
        SlideTackle = "Modules.Actions.SlideTackle",
        Sprint = "Modules.Actions.Sprint",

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
        GoalkeeperPrediction = "Modules.Gameplay.GoalkeeperPrediction",
        HitboxSettings = "Modules.Gameplay.HitboxSettings",
        MatchSettings = "Modules.Gameplay.MatchSettings",
        PracticeBoundaryWorld = "Modules.Gameplay.PracticeBoundaryWorld",
        ServerCooldownGrace = "Modules.Actions.ServerCooldownGrace",
        TuningScope = "Modules.Gameplay.TuningScope",
        ActorTargeting = "Modules.Items.ActorTargeting",
        BarricadeStrikes = "Modules.Items.BarricadeStrikes",
        NetworkSettings = "Modules.NetworkSettings",
        PlayerSettings = "Modules.PlayerSettings",
        Colors = "Modules.Visual.Colors",

        ClientActorTeams = "Client.Gameplay.ActorTeams",
        ClientBallRenderer = "Client.Gameplay.Ball.Renderer",
        ClientChargePathPreview = "Client.Gameplay.Actions.ChargePathPreview",
        ClientDodge = "Client.Gameplay.Actions.Dodge",
        ClientPass = "Client.Gameplay.Actions.Pass",
        ClientShoot = "Client.Gameplay.Actions.Shoot",
        ClientSlideTackle = "Client.Gameplay.Actions.SlideTackleInput",
        ClientVolleyOpportunity = "Client.Gameplay.Actions.VolleyOpportunity",
        ClientKickoffFreeze = "Client.Gameplay.KickoffFreeze",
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

--============================================================================
-- MODULE: Bridge/MatchBridge
--============================================================================
LouisHub.Define("Bridge/MatchBridge", function(Require)
    local Janitor = Require("Core/Janitor")
    local Signal = Require("Core/Signal")
    local GameModules = Require("Bridge/GameModules")

    local MatchBridge = {}
    MatchBridge.__index = MatchBridge

    function MatchBridge.new()
        local self = setmetatable({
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
        return self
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
                local ms = GameModules.Get(GameModules.Paths.MatchSettings)
                if payload.LocalTeamName ~= nil or payload.PlayerTeams ~= nil then
                    self._matchState = payload
                    self._localTeamName = payload.LocalTeamName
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
                elseif ms and payload.Kind == nil then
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
            local tutGoal = tutorial.GetGoalPart()
            if tutGoal then
                return { tutGoal }
            end
        end
        local practice = GameModules.Get(GameModules.Paths.ClientPracticeSession)
        if practice and type(practice.GetGoalParts) == "function" then
            local pracGoals = practice.GetGoalParts()
            if pracGoals and #pracGoals > 0 then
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
            local pGoal = practice.GetDefendedGoalPart()
            if pGoal then
                return pGoal
            end
        end
        local myTeam = self:GetLocalTeamName()
        if not myTeam then
            return nil
        end
        local map = workspace:FindFirstChild("Map")
        local data = map and map:FindFirstChild("Data")
        local teamFolder = data and data:FindFirstChild(myTeam)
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
            return ms.AreItemsEnabled() == true
        end
        return true
    end

    function MatchBridge:AreOwnGoalsEnabled()
        local ms = GameModules.Get(GameModules.Paths.MatchSettings)
        if ms and type(ms.AreOwnGoalsEnabled) == "function" then
            return ms.AreOwnGoalsEnabled() == true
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

--============================================================================
-- MODULE: Bridge/BallBridge
--============================================================================
LouisHub.Define("Bridge/BallBridge", function(Require)
    local GameModules = Require("Bridge/GameModules")

    local BallBridge = {}
    BallBridge.__index = BallBridge

    function BallBridge.new()
        local self = setmetatable({
            _localPlayer = Players and Players.LocalPlayer or nil,
        }, BallBridge)
        return self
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
            return renderer.GetBall()
        end
        return nil
    end

    function BallBridge:GetMatchBallId()
        local renderer = self:GetRenderer()
        if renderer and type(renderer.GetMatchBallId) == "function" then
            return renderer.GetMatchBallId()
        end
        return "MainMatch"
    end

    function BallBridge:GetOwnerUserId()
        local renderer = self:GetRenderer()
        if renderer and type(renderer.GetOwnedUserId) == "function" then
            return renderer.GetOwnedUserId()
        end
        return nil
    end

    function BallBridge:IsLocalOwner()
        if not self._localPlayer then
            return false
        end
        local renderer = self:GetRenderer()
        if renderer and type(renderer.IsBoundBallOwnedBy) == "function" then
            return renderer.IsBoundBallOwnedBy(self._localPlayer.UserId) == true
        end
        return self:GetOwnerUserId() == self._localPlayer.UserId
    end

    function BallBridge:GetPosition()
        local renderer = self:GetRenderer()
        if renderer and type(renderer.GetPosition) == "function" then
            local pos = renderer.GetPosition()
            if pos then
                return pos
            end
        end
        local ball = self:GetBallInstance()
        return ball and ball.Position or nil
    end

    function BallBridge:GetVelocity()
        local renderer = self:GetRenderer()
        if renderer and type(renderer.GetVelocity) == "function" then
            return renderer.GetVelocity()
        end
        return Vector3.new(0, 0, 0)
    end

    function BallBridge:GetAuthoritativeState()
        local renderer = self:GetRenderer()
        if renderer and type(renderer.GetAuthoritativeMovementState) == "function" then
            local state, boundaryWorld = renderer.GetAuthoritativeMovementState()
            if state then
                return state, boundaryWorld
            end
        end
        if renderer and type(renderer.GetMovementState) == "function" then
            return renderer.GetMovementState()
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
            return renderer.GetVolleyLockUserId()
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
        -- Read-only bridge, nothing persistent to clean
    end

    return BallBridge
end)

--============================================================================
-- MODULE: Bridge/PlayerBridge
--============================================================================
LouisHub.Define("Bridge/PlayerBridge", function(Require)
    local GameModules = Require("Bridge/GameModules")

    local PlayerBridge = {}
    PlayerBridge.__index = PlayerBridge

    function PlayerBridge.new(matchBridge)
        local self = setmetatable({
            _localPlayer = Players and Players.LocalPlayer or nil,
            _matchBridge = matchBridge,
        }, PlayerBridge)
        return self
    end

    function PlayerBridge:GetLocalPlayer()
        return self._localPlayer
    end

    function PlayerBridge:GetCharacter()
        return self._localPlayer and self._localPlayer.Character or nil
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
        local ragdoll = GameModules.Get(GameModules.Paths.Ragdoll)
        if ragdoll and type(ragdoll.IsActorRagdolled) == "function" and self._localPlayer then
            local ok, res = pcall(ragdoll.IsActorRagdolled, self._localPlayer, char)
            if ok then
                return res == true
            end
        end
        return false
    end

    function PlayerBridge:IsStunned()
        local char = self:GetCharacter()
        local stun = GameModules.Get(GameModules.Paths.Stun)
        if stun and type(stun.IsActorStunned) == "function" and self._localPlayer then
            local ok, res = pcall(stun.IsActorStunned, self._localPlayer, char)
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
            return modDodge.IsDribbling(char) == true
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
            return modTackle.GetSlidingUntil(char) ~= nil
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
        local locks = GameModules.Get(GameModules.Paths.ActionLocks)
        if locks and type(locks.HasKickBlock) == "function" and self._localPlayer then
            local ok, res = pcall(locks.HasKickBlock, self._localPlayer)
            if ok then
                return res == true
            end
        end
        return false
    end

    function PlayerBridge:HasTackleBlock()
        local locks = GameModules.Get(GameModules.Paths.ActionLocks)
        if locks and type(locks.HasTackleBlock) == "function" and self._localPlayer then
            local ok, res = pcall(locks.HasTackleBlock, self._localPlayer)
            if ok then
                return res == true
            end
        end
        return false
    end

    function PlayerBridge:HasDodgeBlock()
        local locks = GameModules.Get(GameModules.Paths.ActionLocks)
        if locks and type(locks.HasDodgeBlock) == "function" and self._localPlayer then
            local ok, res = pcall(locks.HasDodgeBlock, self._localPlayer)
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
        local kp = GameModules.Get(GameModules.Paths.KickPowerups)
        if kp and type(kp.GetMultiplier) == "function" and self._localPlayer then
            local ok, mul = pcall(kp.GetMultiplier, self._localPlayer)
            if ok and type(mul) == "number" then
                return mul
            end
        end
        return 1
    end

    function PlayerBridge:CanUseRainbowFlick()
        if not self._localPlayer then
            return false
        end
        if self._matchBridge and (self._matchBridge:IsGoalkeeper() or not self._matchBridge:IsRainbowFlickUnlocked()) then
            return false
        end
        if self:IsRagdolled() or self:HasKickBlock() then
            return false
        end
        local rf = GameModules.Get(GameModules.Paths.RainbowFlick)
        if rf and type(rf.IsWindingUp) == "function" and rf.IsWindingUp(self._localPlayer) then
            return false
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
        local models = (actorsMod and type(actorsMod.GetAllCharacterModels) == "function")
            and actorsMod.GetAllCharacterModels()
            or {}

        local teammates = {}
        local enemies = {}
        local enemyGoalkeeper = nil

        for _, char in ipairs(models) do
            if char and char.Parent and char ~= self:GetCharacter() then
                local actor = (actorsMod and actorsMod.GetFromCharacter) and actorsMod.GetFromCharacter(char) or char
                local userId = (actorsMod and actorsMod.GetUserId) and actorsMod.GetUserId(actor) or nil
                local root = char:FindFirstChild("HumanoidRootPart")
                local hum = char:FindFirstChildOfClass("Humanoid")

                local pos = (charMotion and charMotion.GetPosition and charMotion.GetPosition(char))
                    or (root and root.Position)
                local vel = (charMotion and charMotion.GetVelocity and charMotion.GetVelocity(char))
                    or (root and root.AssemblyLinearVelocity)
                    or Vector3.new(0, 0, 0)

                if pos and hum and hum.Health > 0 then
                    local teamName = self._matchBridge and self._matchBridge:GetActorTeamName(actor) or nil
                    local isGk = (ms and ms.IsGoalkeeperCharacter and ms.IsGoalkeeperCharacter(char)) == true
                    local isSliding = (slideTackle and slideTackle.GetSlidingUntil and slideTackle.GetSlidingUntil(char) ~= nil) == true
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
                        Velocity = vel,
                        TeamName = teamName,
                        IsGoalkeeper = isGk,
                        IsSliding = isSliding,
                        IsRagdolled = isRagdolled,
                        IsStunned = isStunned,
                    }

                    if myTeam and teamName == myTeam then
                        table.insert(teammates, info)
                    elseif myTeam and teamName and teamName ~= myTeam then
                        table.insert(enemies, info)
                        if isGk then
                            enemyGoalkeeper = info
                        end
                    end
                end
            end
        end

        return {
            Teammates = teammates,
            Enemies = enemies,
            EnemyGoalkeeper = enemyGoalkeeper,
        }
    end

    function PlayerBridge:Destroy()
        -- Read-only bridge
    end

    return PlayerBridge
end)

--============================================================================
-- BOOTSTRAP PART 1 CORE + BRIDGES
--============================================================================
local StoreClass = LouisHub.Require("Core/Store")
local SchedulerClass = LouisHub.Require("Core/Scheduler")
local MatchBridgeClass = LouisHub.Require("Bridge/MatchBridge")
local BallBridgeClass = LouisHub.Require("Bridge/BallBridge")
local PlayerBridgeClass = LouisHub.Require("Bridge/PlayerBridge")

local store = StoreClass.new()
local scheduler = SchedulerClass.new("LouisHub")
local matchBridge = MatchBridgeClass.new()
local ballBridge = BallBridgeClass.new()
local playerBridge = PlayerBridgeClass.new(matchBridge)

matchBridge:Start()
scheduler:Start()

LouisHub.Context = {
    Store = store,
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
    pcall(function() scheduler:Destroy() end)
    pcall(function() matchBridge:Destroy() end)
    pcall(function() ballBridge:Destroy() end)
    pcall(function() playerBridge:Destroy() end)
    pcall(function() store:Destroy() end)
end)

print(string.format("[LouisHub] Part 1 initialized (%s | Profile: %s | FileSave: %s)",
    matchBridge:GetRoleName(),
    tostring(store:Get("Meta.ActiveProfile")),
    tostring(store:IsFilePersistenceAvailable())
))

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE
-- PART 2: PHYSICS, GOAL TARGET, VOLLEY, PASS, TACKLE & GOALKEEPER ANALYZERS
-- Requires Part 1 (Core/* & Bridge/*) loaded in getgenv().LouisHub
--============================================================================

local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
local LouisHub = GlobalEnv.LouisHub

if type(LouisHub) ~= "table" or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1]) then
    error("[LouisHub] Part 1 must be executed before Part 2!", 2)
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

--============================================================================
-- MODULE: Engine/PhysicsPredictor
--============================================================================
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

        local duration = maxSeconds or 2.2
        local step = stepSeconds or 0.04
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
            local ok, pos, hitTime = pcall(gkPred.GetGoalCrossing, state, boundaryWorld, goalPart, fromTime, horizonSeconds or 3.0)
            if ok and pos then
                return pos, hitTime
            end
        end
        local physics = GameModules.Get(GameModules.Paths.BallPhysics)
        if physics and type(physics.GetFirstBoxEntry) == "function" then
            local ok, pos, hitTime = pcall(physics.GetFirstBoxEntry, state, boundaryWorld, goalPart, fromTime, horizonSeconds or 3.0)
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

--============================================================================
-- MODULE: Engine/GoalTargetSolver (Striker Goal Mouth, Smart Corner, Curve Bypass)
--============================================================================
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

    function GoalTargetSolver:ComputePlacementPoint(mouth, placement, enemyGoalkeeper, startPos)
        if not mouth then
            return nil
        end
        local radius = self._ball:GetBallRadius()
        local latMargin = radius + 0.85
        local vertMargin = radius + 0.65
        local usableHalfW = math.max(0.5, mouth.HalfWidth - latMargin)
        local minY = mouth.BottomY + radius + 0.25
        local maxY = math.max(minY + 0.5, mouth.TopY - vertMargin)
        local midY = (minY + maxY) * 0.5

        local sideSign = 1
        local targetY = minY

        if placement == "TopLeft" then
            sideSign = -1
            targetY = maxY
        elseif placement == "TopRight" then
            sideSign = 1
            targetY = maxY
        elseif placement == "BottomLeft" then
            sideSign = -1
            targetY = minY
        elseif placement == "BottomRight" then
            sideSign = 1
            targetY = minY
        elseif placement == "CenterLow" then
            sideSign = 0
            targetY = minY
        elseif placement == "CenterHigh" then
            sideSign = 0
            targetY = maxY
        else
            -- SmartCorner: aim opposite to where enemy GK is standing/moving
            if enemyGoalkeeper and enemyGoalkeeper.Position then
                local dist = (mouth.Center - startPos).Magnitude
                local estTime = math.clamp(dist / 95, 0.15, 0.75)
                local predictedGkPos = enemyGoalkeeper.Position + flatVec(enemyGoalkeeper.Velocity) * (estTime * 0.45)
                local gkLat = (predictedGkPos - mouth.Center):Dot(mouth.Lateral)
                if math.abs(gkLat) < 0.75 then
                    -- GK dead center: pick side opposite to GK lateral drift or default right
                    local latVel = flatVec(enemyGoalkeeper.Velocity):Dot(mouth.Lateral)
                    sideSign = (latVel >= 0) and -1 or 1
                else
                    sideSign = (gkLat >= 0) and -1 or 1
                end
                targetY = (dist <= 24) and minY or (minY + (maxY - minY) * 0.78)
            else
                local dist = (mouth.Center - startPos).Magnitude
                sideSign = 1
                targetY = (dist <= 24) and minY or midY
            end
        end

        local worldPos = mouth.Center + mouth.Lateral * (usableHalfW * sideSign)
        return Vector3.new(worldPos.X, targetY, worldPos.Z)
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

    function GoalTargetSolver:CheckLaneObstruction(startPos, targetPos, enemies, barricades)
        local laneVec = targetPos - startPos
        local laneDist = laneVec.Magnitude
        if laneDist <= 1e-4 then
            return false, nil
        end
        local laneDir = laneVec / laneDist

        -- Check Barricades first
        for _, part in ipairs(barricades or {}) do
            if part and part.Parent and part:IsA("BasePart") then
                local localStart = part.CFrame:PointToObjectSpace(startPos)
                local localEnd = part.CFrame:PointToObjectSpace(targetPos)
                local distToBox, t = segmentPointDistance(localStart, localEnd, Vector3.new(0, 0, 0))
                local halfDiag = part.Size.Magnitude * 0.5
                if distToBox <= halfDiag + 1.0 and t > 0.02 and t < 0.98 then
                    return true, "Barricade", part.Position
                end
            end
        end

        -- Check enemy defenders (skip GK if right on the goal line; we care about field blockers or GK close rush)
        for _, enemy in ipairs(enemies or {}) do
            if not enemy.IsRagdolled then
                local checkEnd = startPos + laneDir * math.min(laneDist, 42)
                local d, t = segmentPointDistance(startPos, checkEnd, enemy.Position)
                local hitRadius = enemy.IsGoalkeeper and 3.4 or 2.85
                if d <= hitRadius and t > 0.03 and t < 0.96 then
                    return true, enemy.IsGoalkeeper and "Goalkeeper" or "Defender", enemy.Position
                end
            end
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
        local minDist = config.MinShootDistance or 18
        local maxDist = math.min(config.MaxShootDistance or 65, hardCap)
        local quickSnapDist = config.QuickSnapDistance or 16
        local powerMul = self._player:GetPowerupMultiplier()

        if dist > hardCap then
            return {
                InRange = false,
                Zone = "OutOfRange",
                Distance = dist,
                RecommendedMode = "None",
                Reason = "Beyond 100 stud cap",
            }
        end

        if config.RangeMode == "Custom" then
            local okRange = dist >= minDist and dist <= maxDist
            return {
                InRange = okRange,
                Zone = okRange and "CustomRange" or (dist < minDist and "BelowMin" or "AboveMax"),
                Distance = dist,
                RecommendedMode = dist <= quickSnapDist and "QuickSnap" or "Standard",
                Reason = okRange and "Within custom range" or "Outside custom distance",
            }
        end

        -- Smart Range Mode
        local gk = actorsSnapshot and actorsSnapshot.EnemyGoalkeeper
        local gkOutOfPosition = false
        if gk and gk.Position then
            local gkLat = math.abs((gk.Position - goalMouth.Center):Dot(goalMouth.Lateral))
            local gkDepth = (gk.Position - goalMouth.PlanePosition):Dot(goalMouth.Forward)
            gkOutOfPosition = (gkLat > goalMouth.HalfWidth * 0.45) or (gkDepth > 14)
        else
            gkOutOfPosition = true
        end

        if dist <= quickSnapDist then
            return {
                InRange = true,
                Zone = "QuickSnap",
                Distance = dist,
                RecommendedMode = "QuickSnap",
                Reason = "Close range snap shot",
            }
        elseif dist <= maxDist then
            return {
                InRange = true,
                Zone = "SweetSpot",
                Distance = dist,
                RecommendedMode = "Optimal",
                Reason = "Optimal striker range",
            }
        elseif (powerMul > 1 or gkOutOfPosition) and dist <= hardCap then
            return {
                InRange = true,
                Zone = "LongShot",
                Distance = dist,
                RecommendedMode = "FullPower",
                Reason = powerMul > 1 and "Supercharged long shot" or "GK off-line long shot",
            }
        end

        return {
            InRange = false,
            Zone = "TooFarForSmart",
            Distance = dist,
            RecommendedMode = "DribbleCloser",
            Reason = "Move inside sweet spot (" .. math.floor(maxDist) .. " st)",
        }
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

        local shootMod = GameModules.Get(GameModules.Paths.Shoot)
        if shootMod and type(shootMod.GetTargetShotDirection) == "function" then
            local ok, dir = pcall(shootMod.GetTargetShotDirection, startPos, targetPos, 105, Vector3.new(0, 0, 0), 1, 1, flatUnit(aimDir))
            if ok and typeof(dir) == "Vector3" then
                return dir * 105, dir
            end
        end

        return aimDir * 95, aimDir
    end

    function GoalTargetSolver:SolveBestShot(config, actorsSnapshot)
        local char = self._player:GetCharacter()
        local root = self._player:GetRoot()
        if not (char and root) then
            return nil
        end

        local goalParts = self._match:GetOpposingGoalParts()
        local goalPart = goalParts[1]
        if not goalPart then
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
            return nil
        end

        local zoneInfo = self:EvaluateShotZone(startPos, mouth, actorsSnapshot, config)
        local targetPos = self:ComputePlacementPoint(mouth, config.ShotPlacement or "SmartCorner", actorsSnapshot.EnemyGoalkeeper, startPos)
        if not targetPos then
            return nil
        end

        local barricades = self:GetActiveBarricadeParts()
        local blocked, blockKind = self:CheckLaneObstruction(startPos, targetPos, actorsSnapshot.Enemies, barricades)

        local chargeConsts = self:GetShotChargeConstants()
        local minC = chargeConsts.MinimumReleaseSeconds or chargeConsts.MinimumChargeSeconds or 0.08
        local maxC = chargeConsts.MaximumChargeSeconds or 0.65

        local chargeSeconds = maxC
        if config.PowerMode == "Manual" then
            local alpha = math.clamp((config.ManualPowerPercent or 95) / 100, 0.05, 1)
            chargeSeconds = minC + (maxC - minC) * alpha
        elseif config.PowerMode == "Adaptive" then
            if blockKind == "Barricade" then
                chargeSeconds = maxC -- Full power breaks barricades
            elseif zoneInfo.RecommendedMode == "QuickSnap" then
                chargeSeconds = minC + (maxC - minC) * 0.25
            elseif zoneInfo.Distance <= 35 then
                chargeSeconds = minC + (maxC - minC) * 0.72
            else
                chargeSeconds = maxC
            end
        end

        local boundaryWorld = self._ball:GetChargeBoundaryWorld()
        local reportedVel = self._player:GetFlatVelocity()
        local curvedEnabled = GameModules.Get(GameModules.Paths.CurvedKicks)
        local canCurve = curvedEnabled and type(curvedEnabled.IsEnabled) == "function" and curvedEnabled.IsEnabled()

        local curveList = { 0 }
        if canCurve and config.AutoCurveBypass and (blocked or actorsSnapshot.EnemyGoalkeeper) then
            curveList = { 0, -0.65, 0.65, -1, 1 }
        end

        local bestSolution = nil
        local shootMod = GameModules.Get(GameModules.Paths.Shoot)
        local lp = self._player:GetLocalPlayer()
        local userId = lp and lp.UserId or nil
        local myTeam = self._match:GetLocalTeamName()

        for _, curveVal in ipairs(curveList) do
            local launchVel, aimDir = self:ComputeLaunchVelocity(char, chargeSeconds, targetPos, startPos, reportedVel, boundaryWorld, curveVal)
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
                local curveBlocked = false
                if curveVal == 0 and blocked and blockKind ~= "Barricade" then
                    curveBlocked = true
                end
                if not curveBlocked then
                    bestSolution = {
                        GoalPart = goalPart,
                        GoalMouth = mouth,
                        TargetPosition = targetPos,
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
                        Blocked = false,
                        BlockKind = blockKind,
                        VirtualState = virtualState,
                    }
                    break
                end
            end
        end

        if not bestSolution then
            local fallbackVel, fallbackAim = self:ComputeLaunchVelocity(char, chargeSeconds, targetPos, startPos, reportedVel, boundaryWorld, 0)
            bestSolution = {
                GoalPart = goalPart,
                GoalMouth = mouth,
                TargetPosition = targetPos,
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
                Blocked = blocked,
                BlockKind = blockKind,
                VirtualState = nil,
            }
        end

        self._lastSolution = bestSolution
        return bestSolution
    end

    function GoalTargetSolver:GetLastSolution()
        return self._lastSolution
    end

    return GoalTargetSolver
end)

--============================================================================
-- MODULE: Engine/VolleyAnalyzer
--============================================================================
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
            return nil
        end

        if self._match:IsGoalkeeper() then
            return nil
        end

        local ballSnap = self._ball:GetSnapshot()
        if ballSnap.IsLocalOwner then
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
        if headbuttMod and type(headbuttMod.CanHeadbutt) == "function" then
            local ok, ch = pcall(headbuttMod.CanHeadbutt, char, not isLanded)
            if ok then
                canHeadbutt = ch == true
            end
        end

        -- Check if this is our own RainbowFlick falling down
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

--============================================================================
-- MODULE: Engine/PassLaneAnalyzer
--============================================================================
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
                    local blocked, blockKind = self._goalSolver:CheckLaneObstruction(myPos, mate.Position, actorsSnapshot.Enemies, barricades)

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

--============================================================================
-- MODULE: Engine/TackleAnalyzer (Counter-Dribble Threat & Tackle Reach)
--============================================================================
LouisHub.Define("Engine/TackleAnalyzer", function(Require)
    local GameModules = Require("Bridge/GameModules")

    local TackleAnalyzer = {}
    TackleAnalyzer.__index = TackleAnalyzer

    function TackleAnalyzer.new(playerBridge, ballBridge)
        return setmetatable({
            _player = playerBridge,
            _ball = ballBridge,
        }, TackleAnalyzer)
    end

    function TackleAnalyzer:GetReachLimits()
        local st = GameModules.Get(GameModules.Paths.SlideTackle)
        local minR = (st and st.Constants and st.Constants.TargetReachMinimumStuds) or 4
        local maxR = (st and st.Constants and st.Constants.TargetReachMaximumStuds) or 16
        return minR, maxR
    end

    function TackleAnalyzer:FindIncomingTackleThreat(actorsSnapshot, triggerDistance, onlyFacingMe)
        if not self._ball:IsLocalOwner() then
            return nil
        end
        local root = self._player:GetRoot()
        if not root then
            return nil
        end

        local myPos = root.Position
        local maxDist = triggerDistance or 18
        local bestThreat = nil
        local bestDist = math.huge

        for _, enemy in ipairs(actorsSnapshot.Enemies or {}) do
            if enemy.IsSliding and not (enemy.IsRagdolled or enemy.IsStunned) then
                local delta = flatVec(myPos - enemy.Position)
                local dist = delta.Magnitude
                if dist <= maxDist and dist < bestDist then
                    local facingOk = true
                    if onlyFacingMe then
                        local dirToMe = dist > 1e-4 and (delta / dist) or Vector3.new(0, 0, -1)
                        local enemyMoveDir = flatUnit(enemy.Velocity, nil)
                        if not enemyMoveDir and enemy.Root then
                            enemyMoveDir = flatUnit(enemy.Root.CFrame.LookVector, dirToMe)
                        end
                        if enemyMoveDir and enemyMoveDir:Dot(dirToMe) < 0.45 then
                            facingOk = false
                        end
                    end
                    if facingOk then
                        bestDist = dist
                        bestThreat = {
                            Enemy = enemy,
                            Distance = dist,
                        }
                    end
                end
            end
        end

        return bestThreat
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
            for _, enemy in ipairs(actorsSnapshot.Enemies or {}) do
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

--============================================================================
-- MODULE: Engine/GoalkeeperAnalyzer (Pre-Shot Threat, 8-Way Dive & Clear Guard)
--============================================================================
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
        local function handlePresentation(eventType, userId, passType, aimRay, chargeSec, kickDir, startedAt, ...)
            if eventType == "KickChargeStarted" or eventType == "KickChargeUpdated" then
                if type(userId) == "number" then
                    self._activeCharges[userId] = {
                        UserId = userId,
                        PassType = passType,
                        AimRay = aimRay,
                        ChargeSeconds = chargeSec or 0,
                        KickDirection = kickDir,
                        StartedAt = startedAt or os.clock(),
                        UpdatedAt = os.clock(),
                    }
                end
            elseif eventType == "KickChargeCanceled" or eventType == "KickReleased" then
                if type(userId) == "number" then
                    self._activeCharges[userId] = nil
                end
            end
        end

        local teRemote = GameModules.GetRemote("Ball", "TackleEffect")
        if teRemote and teRemote.OnClientEvent then
            self._janitor:Connect(teRemote.OnClientEvent, handlePresentation, "GkTackleEffect")
        end
        local apRemote = GameModules.GetRemote("Ball", "ActionPresentationUpdate")
        if apRemote and apRemote.OnClientEvent then
            self._janitor:Connect(apRemote.OnClientEvent, handlePresentation, "GkActionPres")
        end
    end

    function GoalkeeperAnalyzer:_evaluatePreShotThreat(defendedGoal, boundaryWorld, actorsSnapshot)
        local now = os.clock()
        local myTeam = self._match:GetLocalTeamName()
        local gkPred = GameModules.Get(GameModules.Paths.GoalkeeperPrediction)
        local actorsMod = GameModules.Get(GameModules.Paths.Actors)
        local serverNow = self._ball:GetServerTime()

        local bestThreat = nil
        for uid, charge in pairs(self._activeCharges) do
            if now - charge.UpdatedAt > 2.5 then
                self._activeCharges[uid] = nil
            else
                local actor = actorsMod and actorsMod.GetByUserId and actorsMod.GetByUserId(uid) or nil
                local actorTeam = actor and self._match:GetActorTeamName(actor) or nil
                if actor and (not myTeam or actorTeam ~= myTeam) then
                    local shotState = nil
                    if gkPred and type(gkPred.GetActorShotState) == "function" then
                        local cmd = {
                            Kind = "Kick",
                            PassType = charge.PassType,
                            AimDirection = charge.AimRay,
                            KickDirection = charge.KickDirection,
                            ChargeSeconds = charge.ChargeSeconds,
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

        -- Clear Guard possession timer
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

        -- Pre-shot threat from charging opponents
        local preShotThreat = nil
        if config.PreShotThreatAlert and boundaryWorld then
            preShotThreat = self:_evaluatePreShotThreat(defendedGoal, boundaryWorld, actorsSnapshot)
        end

        -- Live incoming ball threat & 8-Way Dive Advisor
        local incomingThreat = nil
        local diveAdvice = nil

        local state = ballSnap.State
        local myTeam = self._match:GetLocalTeamName()
        local isLiveIncoming = state
            and not ballSnap.IsLocalOwner
            and not state.VolleyUserId
            and (state.Mode == "Airborne" or state.Mode == "Rolling")
            and (ballSnap.Speed >= (config.DiveReactionMinSpeed or 12))

        if isLiveIncoming and boundaryWorld then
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

                local diveMod = GameModules.Get(GameModules.Paths.GoalkeeperDive)
                local diveAssist = GameModules.Get(GameModules.Paths.GoalkeeperDiveAssist)
                local cam = workspace.CurrentCamera
                local basisCF = cam and cam.CFrame or root.CFrame
                local fallbackLook = flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, 1))

                if diveMod and diveAssist and type(diveAssist.FindFlightIntercept) == "function" then
                    local bestMiss = math.huge
                    local bestName = nil
                    local bestDir = nil
                    local bestIntercept = nil
                    local maxSaveHeight = (diveMod.Constants and diveMod.Constants.MaximumSaveHeight) or 9.5
                    local diveDist = (type(diveMod.GetDistance) == "function" and diveMod.GetDistance(char))
                        or (diveMod.Constants and diveMod.Constants.Distance)
                        or 14

                    for _, dirName in ipairs(DIVE_NAMES) do
                        local worldDir = diveMod.GetWorldDirectionByName(dirName, basisCF, fallbackLook)
                        local ctx = {
                            Distance = diveDist,
                            ElapsedSeconds = 0,
                            WarpedSeconds = 0,
                            TravelScale = 1,
                            GetVerticalOffset = function(t)
                                return diveMod.GetVerticalTravel(t)
                            end,
                        }
                        local ok, intercept = pcall(
                            diveAssist.FindFlightIntercept,
                            state,
                            boundaryWorld,
                            root.CFrame,
                            worldDir,
                            ballSnap.ServerTime,
                            ctx
                        )
                        if ok and intercept and intercept.MissDistance < bestMiss then
                            bestMiss = intercept.MissDistance
                            bestName = dirName
                            bestDir = worldDir
                            bestIntercept = intercept
                        end
                    end

                    if bestName then
                        local legalHeight = true
                        if incomingThreat and (incomingThreat.CrossingPosition.Y - root.Position.Y) > maxSaveHeight then
                            legalHeight = false
                        end
                        diveAdvice = {
                            DirectionName = bestName,
                            WorldDirection = bestDir,
                            MissDistance = bestMiss,
                            OffsetSeconds = bestIntercept.OffsetSeconds,
                            IsLegalHeight = legalHeight,
                            IsReachable = bestMiss <= (config.MaxDiveMissStuds or 12),
                            NeedsJump = (not legalHeight) and incomingThreat ~= nil,
                        }
                    end
                elseif incomingThreat then
                    -- Geometric fallback advisor if GoalkeeperDiveAssist constants aren't loaded
                    local toCross = flatVec(incomingThreat.CrossingPosition - root.Position)
                    local worldDir = toCross.Magnitude > 0.1 and toCross.Unit or fallbackLook
                    local relForward = worldDir:Dot(flatUnit(basisCF.LookVector, fallbackLook))
                    local relRight = worldDir:Dot(flatUnit(basisCF.RightVector, Vector3.new(1, 0, 0)))
                    local aimFacing = GameModules.Get(GameModules.Paths.AimFacing)
                    local dirName = (aimFacing and aimFacing.GetDirectionName) and aimFacing.GetDirectionName(relForward, relRight) or "F"
                    diveAdvice = {
                        DirectionName = dirName,
                        WorldDirection = worldDir,
                        MissDistance = toCross.Magnitude,
                        OffsetSeconds = incomingThreat.ETA,
                        IsLegalHeight = (incomingThreat.CrossingPosition.Y - root.Position.Y) <= 9.5,
                        IsReachable = toCross.Magnitude <= 18,
                        NeedsJump = (incomingThreat.CrossingPosition.Y - root.Position.Y) > 7.5,
                    }
                end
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

--============================================================================
-- BOOTSTRAP PART 2 ENGINES
--============================================================================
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
local tackleAnalyzer = TackleAnalyzerClass.new(ctx.Player, ctx.Ball)
local goalkeeperAnalyzer = GoalkeeperAnalyzerClass.new(ctx.Match, ctx.Ball, ctx.Player, physicsPredictor)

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
    pcall(function() goalkeeperAnalyzer:Destroy() end)
end)

LouisHub.PartLoaded[2] = true
print("[LouisHub] Part 2 initialized (Physics, GoalSolver, Volley, PassLane, Tackle & GK Analyzers ready)")

Ringkasan Part 2 yang Baru Aktif

  - Engine/PhysicsPredictor: Simulasi lintasan bola Airborne / Rolling, deteksi
    pantulan dinding & barikade, dan prediksi titik jatuh (Landing).
  - Engine/GoalTargetSolver: Solver sudut gawang (SmartCorner yang membaca
    posisi & arah gerak kiper lawan), 3 Zona Jarak Smart (QuickSnap, SweetSpot,
    LongShot max 100 studs), Anti-Block Gate, Adaptive Power (otomatis Full
    Power jika ada Barikade), dan Auto Curve Bypass.
  - Engine/VolleyAnalyzer: Deteksi jendela Volley, BicycleKick, Headbutt, plus
    pelacak turunnya bola pasca-RainbowFlick (IsOwnFlickReady).
  - Engine/PassLaneAnalyzer & Engine/TackleAnalyzer: Penilaian jalur umpan
    bersih + detektor SlideTackle musuh untuk memicu counter-dribble.
  - Engine/GoalkeeperAnalyzer: Pre-shot threat saat striker lawan masih charge,
    8-way dive advisor, dan Clear Guard timer.

Silakan bilang "Lanjut Part 3" untuk masuk ke Automation (ActionDispatcher,
StrikerController, GoalkeeperController, SprintController) & Visuals
(TrajectoryOverlay3D, PitchRadar2D, WorldIndicators)!

Berikut adalah Part 3 (Automation/* & Visuals/*) untuk Louis Hub — Illegal
Soccer Suite.

Fitur yang Aktif di Part 3

1.  Automation/ActionDispatcher:
      - Mengeksekusi aksi lewat API resmi game (Controls.CreateInput,
        Shoot.HandleInputBegan/Ended, Shoot.TryHeadbutt, Dodge.HandleInputBegan,
        GoalkeeperRole.Dive, Movement.Jump, Sprint.SetBlocked,
        Controls.GetActionBindInputs) tanpa monkey-patching.
      - Dilengkapi penyelarasan kamera yang halus saat eksekusi Auto Shoot /
        Auto Volley / Smart Dive agar tembakan & dive akurat menuju target.
2.  Automation/SprintController:
      - Menjalankan Stamina Guard (Anti-Exhaustion) menggunakan
        Sprint.SetBlocked("LouisHubStaminaGuard", ...) dengan hysteresis
        (memutus sprint sebelum menyentuh 0%, lalu membuka lagi setelah pulih di
        atas batas aman agar tidak pernah kena hukuman isi ulang 100%).
3.  Automation/StrikerController:
      - Auto Shoot (Direct, FlickBicycle, atau SmartAuto + SmartCorner +
        Adaptive Power + Anti-Block Gate + Auto Curve Bypass).
      - Auto Volley Shoot (otomatis mendeteksi bola tinggi -> Jump + Bicycle /
        Headbutt, vs bola tanah -> Ground Volley).
      - Flick-to-Volley Combo (tombol keybind/HUD: picu RainbowFlick -> tunggu
        bola turun IsOwnFlickReady -> otomatis Jump + Bicycle Shot ke sudut
        gawang).
      - Auto Dribble (otomatis counter SlideTackle musuh dengan Dodge).
4.  Automation/GoalkeeperController:
      - Auto Dive (hanya bereaksi saat bola benar-benar sudah ditendang menuju
        gawang—anti tertipu feint—mengarahkan dive ke sudut terbaik dari
        GoalkeeperAnalyzer, plus AutoJumpHighBall jika bola di atas jangkauan
        dive rendah).
      - Smart Dive (eksekusi manual satu tombol SmartDiveKey yang otomatis
        mengarahkan sudut terbaik saat ditekan).
5.  Visuals/TrajectoryOverlay3D, Visuals/PitchRadar2D, Visuals/WorldIndicators:
      - Visual garis kurva 3D multi-pantulan, titik jatuh bola, crosshair target
        sudut gawang, threat alert kiper, 2D Tactical Pitch Radar, pass-lane
        marker, dan tackle reach ring (semua ditempatkan di CurrentCamera /
        RootGui aman agar tidak mengganggu raycast game).

Cara Pakai: Pastikan Part 1 dan Part 2 sudah dijalankan, lalu jalankan Part 3
ini.

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE
-- PART 3: AUTOMATION CONTROLLERS & 2D/3D VISUAL OVERLAYS
-- Requires Part 1 & Part 2 loaded in getgenv().LouisHub
--============================================================================

local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
local LouisHub = GlobalEnv.LouisHub

if type(LouisHub) ~= "table" or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1] and LouisHub.PartLoaded[2]) then
    error("[LouisHub] Part 1 and Part 2 must be executed before Part 3!", 2)
end

local Players = LouisHub.SafeService("Players")
local RunService = LouisHub.SafeService("RunService")
local UserInputService = LouisHub.SafeService("UserInputService")
local CoreGui = LouisHub.SafeService("CoreGui")

local function createExecutorGui(name)
    local gui = Instance.new("ScreenGui")
    gui.Name = name
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 50

    local parented = false
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            local pOk = pcall(function()
                gui.Parent = hui
            end)
            if pOk and gui.Parent then
                parented = true
            end
        end
    end
    if not parented and CoreGui then
        local pOk = pcall(function()
            gui.Parent = CoreGui
        end)
        if pOk and gui.Parent then
            parented = true
        end
    end
    if not parented and Players and Players.LocalPlayer then
        local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui") or Players.LocalPlayer:WaitForChild("PlayerGui", 5)
        if pg then
            gui.Parent = pg
        end
    end
    return gui
end

--============================================================================
-- MODULE: Automation/ActionDispatcher (Native Game API + Safe Aim Helper)
--============================================================================
LouisHub.Define("Automation/ActionDispatcher", function(Require)
    local GameModules = Require("Bridge/GameModules")

    local ActionDispatcher = {}
    ActionDispatcher.__index = ActionDispatcher

    function ActionDispatcher.new(playerBridge, ballBridge, matchBridge)
        return setmetatable({
            _player = playerBridge,
            _ball = ballBridge,
            _match = matchBridge,
            _isShootingSequence = false,
            _lastActionAt = {},
        }, ActionDispatcher)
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

    function ActionDispatcher:AimCameraAtDirection(worldDir)
        local cam = workspace.CurrentCamera
        if not (cam and typeof(worldDir) == "Vector3" and worldDir.Magnitude > 1e-4) then
            return false
        end
        local dir = worldDir.Unit
        local pos = cam.CFrame.Position
        local focusDist = math.max(8, (cam.Focus.Position - pos).Magnitude)
        cam.CFrame = CFrame.lookAt(pos, pos + dir * focusDist)
        return true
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

    function ActionDispatcher:TriggerDribble()
        if not self:CanAttempt("Dodge", 0.25) then
            return false
        end
        if not self._ball:IsLocalOwner() then
            return false
        end
        if not self._player:IsLanded() or self._player:IsRagdolled() or self._player:HasDodgeBlock() then
            return false
        end
        local clientDodge = GameModules.Get(GameModules.Paths.ClientDodge)
        if clientDodge and type(clientDodge.HandleInputBegan) == "function" then
            local inp = self:CreateActionInput("Dribble")
            local ok, handled = pcall(clientDodge.HandleInputBegan, inp, false)
            if ok and handled then
                return true
            end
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

        -- Preferred path: Press bound RainbowFlick key via VirtualInputManager (triggers exact Gameplay.lua handler)
        if controls and type(controls.GetActionBindInputs) == "function" and vim then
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

        -- Mobile / No-VIM Fallback: Official ActionRemoteProtocol command
        local proto = GameModules.Get(GameModules.Paths.ActionRemoteProtocol)
        local cmds = GameModules.Get(GameModules.Paths.ActionCommands)
        local rfMod = GameModules.Get(GameModules.Paths.RainbowFlick)
        local root = self._player:GetRoot()
        if proto and cmds and rfMod and root then
            local shotTime = self._ball:GetServerTime()
            local cmd = cmds.RainbowFlick({ ShotTime = shotTime })
            proto.Send(cmd)
            if type(rfMod.SetWindingUpUntil) == "function" then
                rfMod.SetWindingUpUntil(
                    self._player:GetLocalPlayer(),
                    shotTime + ((rfMod.Constants and rfMod.Constants.BallDetachSeconds) or 0.25) + 0.15
                )
            end
            return true
        end

        return false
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
        local kickInput = self:CreateActionInput("Kick")

        -- Align camera cleanly toward computed launch aim vector
        if solution and solution.TargetPosition then
            local aimPoint = solution.TargetPosition
            if solution.AimDirection and solution.LaunchPosition then
                local dist = (solution.TargetPosition - solution.LaunchPosition).Magnitude
                aimPoint = solution.LaunchPosition + solution.AimDirection * math.max(dist, 12)
            end
            self:AimCameraAtPoint(aimPoint)
        end

        local okBegin, began = pcall(clientShoot.HandleInputBegan, kickInput, false)
        if not (okBegin and began) then
            self._isShootingSequence = false
            return false
        end

        local holdTime = math.clamp((solution and solution.ChargeSeconds) or 0.25, 0.05, 0.75)
        if isVolley then
            -- Volley auto-delays release until VolleyArriveAt inside Shoot.lua; small hold keeps charge active cleanly
            holdTime = math.min(holdTime, 0.12)
        end

        task.delay(holdTime, function()
            if LouisHub._destroyed then
                self._isShootingSequence = false
                return
            end
            if solution and solution.TargetPosition then
                local aimPoint = solution.TargetPosition
                if solution.AimDirection and solution.LaunchPosition then
                    local dist = (solution.TargetPosition - solution.LaunchPosition).Magnitude
                    aimPoint = solution.LaunchPosition + solution.AimDirection * math.max(dist, 12)
                end
                self:AimCameraAtPoint(aimPoint)
            end
            pcall(clientShoot.HandleInputEnded, kickInput)
            task.delay(0.12, function()
                self._isShootingSequence = false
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

        -- Aim camera along desired dive direction so GoalkeeperRole.Dive() picks 'F' toward intercept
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

    return ActionDispatcher
end)

--============================================================================
-- MODULE: Automation/SprintController (Legal Stamina Guard / Anti-Exhaustion)
--============================================================================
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

        local stamina = self._player:GetStamina()
        local floorAlpha = math.clamp((self._store:Get("Striker.StaminaFloorPercent") or 10) / 100, 0.03, 0.45)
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

--============================================================================
-- MODULE: Automation/StrikerController
--============================================================================
LouisHub.Define("Automation/StrikerController", function(Require)
    local GameModules = Require("Bridge/GameModules")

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
        local ballSnap = self._ball:GetSnapshot()

        -- 1. Counter-Tackle Auto Dribble (Highest priority when carrying ball)
        if cfg.AutoDribble and ballSnap.IsLocalOwner then
            local threat = self._engines.Tackle:FindIncomingTackleThreat(
                actorsSnapshot,
                cfg.DribbleTriggerDistance or 18,
                cfg.DribbleOnlyFacingMe ~= false
            )
            if threat then
                if self._dispatcher:TriggerDribble() then
                    self._flickComboActive = false
                    self._lastStatus = "AutoDribble!"
                    return
                end
            end
        end

        -- 2. Pass Lane Radar (updates cached candidates for visuals/HUD)
        if cfg.PassLaneRadar and ballSnap.IsLocalOwner then
            self._engines.PassLane:Evaluate(actorsSnapshot)
        end

        -- 3. Solve Shot Target & Zone
        local shotSolution = self._engines.GoalSolver:SolveBestShot(cfg, actorsSnapshot)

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
                        local vSol = shotSolution or {
                            TargetPosition = volleyEval and nil,
                            ChargeSeconds = 0.25,
                        }
                        if self._engines.GoalSolver:GetLastSolution() then
                            vSol = self._engines.GoalSolver:GetLastSolution()
                        end
                        if self._dispatcher:ExecuteShot(vSol, true) then
                            self._flickComboActive = false
                            self._lastStatus = "FlickCombo: BicycleShot!"
                            return
                        end
                    end
                end
            end
        end

        -- 5. Auto Volley / Auto Bicycle / Auto Headbutt (Incoming Ball from Teammate or Rebound)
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
                        }, actorsSnapshot)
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
                            HardCapDistance = 100,
                            MinShootDistance = 0,
                            MaxShootDistance = cfg.VolleyMaxDistance or 85,
                            RangeMode = "Custom",
                        }, actorsSnapshot)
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
                    if cfg.AntiBlockGate and shotSolution.Blocked then
                        self._lastStatus = "ShootHeld (" .. tostring(shotSolution.BlockKind) .. " blocking)"
                        return
                    end

                    local mode = cfg.ShotMode or "SmartAuto"
                    if mode == "FlickBicycle" then
                        if self:TriggerFlickCombo() then
                            return
                        end
                    elseif mode == "SmartAuto" then
                        -- In SmartAuto: use Flick->Bicycle if defender is close ahead & Flick is ready & not in QuickSnap range
                        local defenderAhead = shotSolution.BlockKind == "Defender"
                        if defenderAhead and shotSolution.Zone.Distance > (cfg.QuickSnapDistance or 16) and self._player:CanUseRainbowFlick() then
                            if self:TriggerFlickCombo() then
                                return
                            end
                        end
                    end

                    if self._dispatcher:ExecuteShot(shotSolution, false) then
                        self._lastStatus = string.format("AutoShoot (%s | %.0fst)", tostring(cfg.ShotPlacement), shotSolution.Zone.Distance)
                        return
                    end
                else
                    self._lastStatus = shotSolution.Zone.Reason or "OutOfRange"
                end
            end
        elseif shotSolution then
            self._lastStatus = shotSolution.Zone.InRange and ("Ready: " .. shotSolution.Zone.Zone) or shotSolution.Zone.Zone
        else
            self._lastStatus = "Idle"
        end
    end

    return StrikerController
end)

--============================================================================
-- MODULE: Automation/GoalkeeperController
--============================================================================
LouisHub.Define("Automation/GoalkeeperController", function(Require)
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

        local threat = analysis.IncomingThreat
        local advice = analysis.DiveAdvice

        if cfg.AutoDive and threat and advice and not self._player:IsRagdolled() then
            -- React only when ball is actually inbound toward our goal & within realistic dive window
            if threat.ETA <= 0.72 and threat.ETA >= 0.03 then
                if advice.NeedsJump and cfg.AutoJumpHighBall then
                    if self._dispatcher:TriggerJump() then
                        self._lastStatus = "AutoSave: Jump"
                        return
                    end
                elseif advice.IsLegalHeight and advice.IsReachable then
                    if self._dispatcher:ExecuteGoalkeeperDive(advice.WorldDirection) then
                        self._lastStatus = "AutoDive: " .. tostring(advice.DirectionName)
                        return
                    end
                end
            end
        end

        if threat and advice then
            self._lastStatus = string.format("Threat %.1fs | Best: %s", threat.ETA, tostring(advice.DirectionName))
        elseif analysis.PreShotThreat then
            self._lastStatus = string.format("PreShot Alert (%.1fs)", analysis.PreShotThreat.ETA)
        else
            self._lastStatus = "Guarding Goal"
        end
    end

    return GoalkeeperController
end)

--============================================================================
-- MODULE: Visuals/TrajectoryOverlay3D (Pooled 3D Arc, Bounce & Target Markers)
--============================================================================
LouisHub.Define("Visuals/TrajectoryOverlay3D", function(Require)
    local Janitor = Require("Core/Janitor")

    local TrajectoryOverlay3D = {}
    TrajectoryOverlay3D.__index = TrajectoryOverlay3D

    local MAX_SEGMENTS = 32
    local MAX_BOUNCES = 3

    function TrajectoryOverlay3D.new(store, matchBridge, ballBridge, engines)
        local self = setmetatable({
            _janitor = Janitor.new(),
            _store = store,
            _match = matchBridge,
            _ball = ballBridge,
            _engines = engines,
            _folder = nil,
            _segments = {},
            _bounceRings = {},
            _landingRing = nil,
            _targetMarker = nil,
            _gkThreatMarker = nil,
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

        -- Striker Mode
        local shotSol = self._engines.GoalSolver:GetLastSolution()
        if visCfg.ShowGoalTargetMarker and shotSol and shotSol.TargetPosition then
            self._targetMarker.Position = shotSol.TargetPosition
            self._targetMarker.Color = shotSol.Blocked and Color3.fromRGB(255, 95, 95)
                or (shotSol.Zone.InRange and Color3.fromRGB(70, 255, 150) or Color3.fromRGB(255, 200, 75))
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
                self:_renderArcPoints(traj.Points, accentColor)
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

--============================================================================
-- MODULE: Visuals/WorldIndicators (Pass Target, GK Dive Arrow, Tackle Ring)
--============================================================================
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
        -- Pass Target Billboard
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

        -- Tackle Reach Ring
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

        -- GK Dive Advisor Floating Banner
        local gkBanner = Instance.new("Frame")
        gkBanner.Name = "LouisHub_GKAdvisor"
        gkBanner.AnchorPoint = Vector2.new(0.5, 0)
        gkBanner.Position = UDim2.new(0.5, 0, 0.17, 0)
        gkBanner.Size = UDim2.fromOffset(260, 32)
        gkBanner.BackgroundColor3 = Color3.fromRGB(22, 16, 20)
        gkBanner.BackgroundTransparency = 0.18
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
        gkTxt.TextSize = 12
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

        -- 1. Pass Lane Marker (Striker carrying ball)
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

        -- 2. Tackle Reach Ring (Striker off-ball)
        local cam = workspace.CurrentCamera
        if cam and self._tackleRing.Parent ~= cam then
            self._tackleRing.Parent = cam
        end
        if not isGk and root and self._store:Get("Striker.TackleReachRing") and not self._ball:IsLocalOwner() then
            local minR, maxR = self._engines.Tackle:GetReachLimits()
            local ballPos = self._ball:GetPosition()
            local inRange = ballPos and ((ballPos - root.Position) * Vector3.new(1, 0, 1)).Magnitude <= maxR
            self._tackleRing.Size = Vector3.new(0.08, maxR * 2, maxR * 2)
            self._tackleRing.CFrame = CFrame.new(root.Position.X, root.Position.Y - 2.6, root.Position.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
            self._tackleRing.Color = inRange and Color3.fromRGB(70, 255, 150) or Color3.fromRGB(64, 196, 255)
            self._tackleRing.Transparency = inRange and 0.68 or 0.86
        else
            self._tackleRing.Transparency = 1
        end

        -- 3. Goalkeeper Threat & Dive Advisor Banner
        if isGk and self._store:Get("Goalkeeper.DiveAdvisor") then
            local analysis = self._engines.Goalkeeper:GetLastAnalysis()
            if analysis and analysis.IncomingThreat and analysis.DiveAdvice then
                local adv = analysis.DiveAdvice
                local tag = adv.NeedsJump and "JUMP" or ("DIVE " .. tostring(adv.DirectionName))
                self._gkBannerText.Text = string.format("INBOUND %.2fs  |  %s  |  %s",
                    analysis.IncomingThreat.ETA,
                    tag,
                    adv.IsLegalHeight and "LEGAL SAVE" or "HIGH BALL"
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

--============================================================================
-- MODULE: Visuals/PitchRadar2D (Top-Down Tactical Minimap)
--============================================================================
LouisHub.Define("Visuals/PitchRadar2D", function(Require)
    local Janitor = Require("Core/Janitor")

    local PitchRadar2D = {}
    PitchRadar2D.__index = PitchRadar2D

    local MAX_PLAYER_DOTS = 24
    local MAX_BARRICADES = 12

    function PitchRadar2D.new(store, matchBridge, ballBridge, playerBridge, engines, rootGui)
        local self = setmetatable({
            _janitor = Janitor.new(),
            _store = store,
            _match = matchBridge,
            _ball = ballBridge,
            _player = playerBridge,
            _engines = engines,
            _rootGui = rootGui,
            _container = nil,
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

    function PitchRadar2D:_buildUI()
        local size = self._store:Get("Visuals.RadarSize") or 168
        local frame = Instance.new("Frame")
        frame.Name = "LouisHub_PitchRadar"
        frame.Position = UDim2.new(0, 14, 0.5, -size * 0.65)
        frame.Size = UDim2.fromOffset(size, math.floor(size * 1.35))
        frame.BackgroundColor3 = Color3.fromRGB(12, 16, 22)
        frame.BackgroundTransparency = 0.18
        frame.Parent = self._rootGui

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
        title.Text = "LOUIS HUB RADAR"
        title.Parent = frame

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

        -- Draggable when HUD unlocked
        local dragging = false
        local dragStart, startPos
        self._janitor:Connect(frame.InputBegan, function(input)
            if self._store:Get("UI.HudLocked") then
                return
            end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = frame.Position
            end
        end)
        self._janitor:Connect(UserInputService.InputChanged, function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
        self._janitor:Connect(UserInputService.InputEnded, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        self._container = frame
        self._pitchArea = pitch
        self._janitor:Add(frame, "Destroy")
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
            -- Orient radar so opposing goal is always at top (Y = 0)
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

        local size = self._store:Get("Visuals.RadarSize") or 168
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

--============================================================================
-- BOOTSTRAP PART 3 AUTOMATION + VISUALS
--============================================================================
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

local actionDispatcher = ActionDispatcherClass.new(ctx.Player, ctx.Ball, ctx.Match)
local sprintController = SprintControllerClass.new(ctx.Store, ctx.Player, ctx.Match)
local strikerController = StrikerControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, actionDispatcher)
local goalkeeperController = GoalkeeperControllerClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, actionDispatcher)

local trajectoryOverlay3D = TrajectoryOverlay3DClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Engines)
local worldIndicators = WorldIndicatorsClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)
local pitchRadar2D = PitchRadar2DClass.new(ctx.Store, ctx.Match, ctx.Ball, ctx.Player, ctx.Engines, rootGui)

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

-- Heartbeat Loop: Actors Snapshot + Stamina Guard + Striker/GK Controllers
ctx.Scheduler:AddHeartbeat("LouisHub_Automation", 0, function()
    latestActorsSnapshot = ctx.Player:GetAllActorsSnapshot()
    sprintController:Step()
    if ctx.Match:IsGoalkeeper() then
        goalkeeperController:Step()
    else
        strikerController:Step(latestActorsSnapshot)
    end
end)

-- RenderStep Loop: 3D Arc, World Indicators & 2D Radar
ctx.Scheduler:AddRenderStep("LouisHub_Visuals", 0, function()
    trajectoryOverlay3D:Render()
    worldIndicators:Render()
    pitchRadar2D:Render(latestActorsSnapshot)
end)

-- Hotkeys for Flick Combo & Smart Dive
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
print("[LouisHub] Part 3 initialized (Striker & GK Automation + 2D Radar + 3D Trajectory active)")

--============================================================================
-- LOUIS HUB // ILLEGAL SOCCER SUITE
-- PART 4: TACTICAL UI DASHBOARD, QUICK BAR, TELEMETRY & CONFIG MANAGER
-- Requires Part 1, Part 2 & Part 3 loaded in getgenv().LouisHub
--============================================================================

local GlobalEnv = (type(getgenv) == "function" and getgenv()) or _G
local LouisHub = GlobalEnv.LouisHub

if type(LouisHub) ~= "table"
    or not (LouisHub.PartLoaded and LouisHub.PartLoaded[1] and LouisHub.PartLoaded[2] and LouisHub.PartLoaded[3])
then
    error("[LouisHub] Parts 1, 2, and 3 must be executed before Part 4!", 2)
end

local UserInputService = LouisHub.SafeService("UserInputService")
local TweenService = LouisHub.SafeService("TweenService")

--============================================================================
-- MODULE: UI/Theme
--============================================================================
LouisHub.Define("UI/Theme", function()
    return {
        Colors = {
            BgMain = Color3.fromRGB(13, 17, 24),
            BgCard = Color3.fromRGB(20, 26, 36),
            BgControl = Color3.fromRGB(28, 36, 49),
            BgHover = Color3.fromRGB(36, 46, 62),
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

--============================================================================
-- MODULE: UI/Components
--============================================================================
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
            return
        end
        local info = TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        TweenService:Create(inst, info, props):Play()
    end

    function Components.MakeDraggable(dragHandle, moveTarget, janitor, isLockedFn, onMoved)
        local dragging = false
        local dragInput = nil
        local dragStart = nil
        local startPos = nil

        janitor:Connect(dragHandle.InputBegan, function(input)
            if isLockedFn and isLockedFn() then
                return
            end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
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
                moveTarget.Position = UDim2.new(
                    startPos.X.Scale,
                    startPos.X.Offset + delta.X,
                    startPos.Y.Scale,
                    startPos.Y.Offset + delta.Y
                )
            end
        end)

        janitor:Connect(UserInputService.InputEnded, function(input)
            if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                dragInput = nil
                if onMoved then
                    onMoved(moveTarget.Position)
                end
            end
        end)
    end

    function Components.SectionHeader(parent, titleText, order)
        local lbl = Instance.new("TextLabel")
        lbl.Name = "Section_" .. titleText
        lbl.LayoutOrder = order
        lbl.Size = UDim2.new(1, 0, 0, 22)
        lbl.BackgroundTransparency = 1
        lbl.Font = F.Bold
        lbl.TextSize = 11
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextColor3 = C.Accent
        lbl.Text = string.upper(titleText)
        lbl.Parent = parent
        return lbl
    end

    function Components.Toggle(parent, store, janitor, labelText, configPath, order, subtitleText)
        local row = Instance.new("Frame")
        row.Name = "Toggle_" .. configPath
        row.LayoutOrder = order
        row.Size = UDim2.new(1, 0, 0, subtitleText and 46 or 36)
        row.BackgroundColor3 = C.BgCard
        row.BorderSizePixel = 0
        row.Parent = parent
        Components.Round(row, 8)
        Components.Stroke(row, C.Stroke, 1, 0.35)

        local title = Instance.new("TextLabel")
        title.Position = UDim2.fromOffset(12, subtitleText and 5 or 0)
        title.Size = UDim2.new(1, -70, 0, subtitleText and 18 or 36)
        title.BackgroundTransparency = 1
        title.Font = F.Medium
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextColor3 = C.TextPrimary
        title.Text = labelText
        title.Parent = row

        if subtitleText then
            local sub = Instance.new("TextLabel")
            sub.Position = UDim2.fromOffset(12, 23)
            sub.Size = UDim2.new(1, -70, 0, 16)
            sub.BackgroundTransparency = 1
            sub.Font = F.Regular
            sub.TextSize = 10
            sub.TextXAlignment = Enum.TextXAlignment.Left
            sub.TextColor3 = C.TextMuted
            sub.Text = subtitleText
            sub.Parent = row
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

        local function refresh(val)
            local on = val == true
            Components.Tween(switch, 0.14, {
                BackgroundColor3 = on and C.AccentDark or C.BgControl,
            })
            Components.Tween(knob, 0.14, {
                Position = on and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
                BackgroundColor3 = on and C.Accent or C.TextMuted,
            })
        end

        refresh(store:Get(configPath))
        janitor:Add(store:OnChanged(configPath, refresh))

        janitor:Connect(switch.MouseButton1Click, function()
            store:Set(configPath, not (store:Get(configPath) == true))
        end)

        return row
    end

    function Components.Slider(parent, store, janitor, scrollFrame, labelText, configPath, minVal, maxVal, stepVal, suffix, order)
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
        title.Text = labelText
        title.Parent = row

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

    function Components.Selector(parent, store, janitor, labelText, configPath, options, order)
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
        title.Text = labelText
        title.Parent = row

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
            btn.Text = "< " .. tostring(val or options[1]) .. " >"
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

    function Components.Keybind(parent, store, janitor, labelText, configPath, order)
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
        title.Text = labelText
        title.Parent = row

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
            btn.Text = "Press Key..."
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

    function Components.Button(parent, janitor, text, bgColor, textColor, order, onClick)
        local btn = Instance.new("TextButton")
        btn.Name = "Btn_" .. text
        btn.LayoutOrder = order
        btn.Size = UDim2.new(1, 0, 0, 34)
        btn.BackgroundColor3 = bgColor or C.BgControl
        btn.AutoButtonColor = false
        btn.Font = F.Bold
        btn.TextSize = 12
        btn.TextColor3 = textColor or C.TextPrimary
        btn.Text = text
        btn.Parent = parent
        Components.Round(btn, 8)
        Components.Stroke(btn, C.Stroke, 1, 0.25)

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

--============================================================================
-- MODULE: UI/ToastManager
--============================================================================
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
        container.AnchorPoint = Vector2.new(1, 1)
        container.Position = UDim2.new(1, -16, 1, -16)
        container.Size = UDim2.fromOffset(260, 220)
        container.BackgroundTransparency = 1
        container.ZIndex = 30
        container.Parent = rootGui

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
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
        card.Size = UDim2.new(1, 0, 0, 34)
        card.BackgroundColor3 = C.BgMain
        card.BackgroundTransparency = 0.08
        card.ZIndex = 31
        card.Parent = self._container
        Components.Round(card, 8)
        Components.Stroke(card, accentColor or C.Accent, 1.3, 0.15)

        local lbl = Instance.new("TextLabel")
        lbl.Position = UDim2.fromOffset(10, 0)
        lbl.Size = UDim2.new(1, -20, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = F.Medium
        lbl.TextSize = 11
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextColor3 = C.TextPrimary
        lbl.TextTruncate = Enum.TextTruncate.AtEnd
        lbl.Text = "Louis Hub: " .. tostring(message)
        lbl.ZIndex = 32
        lbl.Parent = card

        task.delay(duration or 2.4, function()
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

--============================================================================
-- MODULE: UI/TelemetryStrip & QuickBar (Role-Separated HUD)
--============================================================================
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
            _telemetryPill = nil,
            _telemetryLabel = nil,
            _quickBar = nil,
            _strikerRow = nil,
            _gkRow = nil,
            _strikerToggles = {},
            _gkToggles = {},
            _isGk = false,
        }, QuickHud)
        self:_build()
        return self
    end

    function QuickHud:_makeQuickToggle(parent, text, configPath, order, registryTable)
        local btn = Instance.new("TextButton")
        btn.Name = "Q_" .. text
        btn.LayoutOrder = order
        btn.Size = UDim2.fromOffset(78, 28)
        btn.AutoButtonColor = false
        btn.BackgroundColor3 = C.BgMain
        btn.BackgroundTransparency = 0.12
        btn.Font = F.Bold
        btn.TextSize = 10
        btn.TextColor3 = C.TextMuted
        btn.Text = text
        btn.Parent = parent
        Components.Round(btn, 7)
        local stroke = Components.Stroke(btn, C.Stroke, 1.2, 0.2)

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

    function QuickHud:_makeActionBtn(parent, text, accentColor, order, onClick)
        local btn = Instance.new("TextButton")
        btn.Name = "A_" .. text
        btn.LayoutOrder = order
        btn.Size = UDim2.fromOffset(82, 28)
        btn.AutoButtonColor = false
        btn.BackgroundColor3 = accentColor
        btn.BackgroundTransparency = 0.15
        btn.Font = F.Bold
        btn.TextSize = 10
        btn.TextColor3 = C.TextPrimary
        btn.Text = text
        btn.Parent = parent
        Components.Round(btn, 7)
        Components.Stroke(btn, accentColor, 1.2, 0.1)

        self._janitor:Connect(btn.MouseButton1Click, function()
            if onClick then
                onClick()
            end
        end)
        return btn
    end

    function QuickHud:_build()
        -- 1. Top Telemetry Pill
        local pill = Instance.new("Frame")
        pill.Name = "LouisHub_TelemetryPill"
        pill.AnchorPoint = Vector2.new(0.5, 0)
        pill.Position = UDim2.new(0.5, 0, 0, 10)
        pill.Size = UDim2.fromOffset(388, 30)
        pill.BackgroundColor3 = C.BgMain
        pill.BackgroundTransparency = 0.14
        pill.Parent = self._rootGui
        Components.Round(pill, 15)
        Components.Stroke(pill, C.Accent, 1.2, 0.35)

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

        Components.MakeDraggable(pill, pill, self._janitor, function()
            return self._ctx.Store:Get("UI.HudLocked") == true
        end)

        self._telemetryPill = pill
        self._telemetryLabel = pillText
        self._janitor:Add(pill, "Destroy")

        -- 2. Bottom Quick Action Bar (Role-Separated)
        local bar = Instance.new("Frame")
        bar.Name = "LouisHub_QuickBar"
        bar.AnchorPoint = Vector2.new(0.5, 1)
        bar.Position = UDim2.new(0.5, 0, 1, -76)
        bar.Size = UDim2.fromOffset(426, 36)
        bar.BackgroundColor3 = C.BgMain
        bar.BackgroundTransparency = 0.22
        bar.Parent = self._rootGui
        Components.Round(bar, 10)
        Components.Stroke(bar, C.Stroke, 1.2, 0.25)

        Components.MakeDraggable(bar, bar, self._janitor, function()
            return self._ctx.Store:Get("UI.HudLocked") == true
        end)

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
        self:_makeQuickToggle(strikerRow, "SHOOT", "Striker.AutoShoot", 1, self._strikerToggles)
        self:_makeQuickToggle(strikerRow, "VOLLEY", "Striker.AutoVolley", 2, self._strikerToggles)
        self:_makeQuickToggle(strikerRow, "DRIBBLE", "Striker.AutoDribble", 3, self._strikerToggles)
        self:_makeActionBtn(strikerRow, "FLICK SHOT", Color3.fromRGB(165, 92, 235), 4, function()
            self._ctx.Automation.Striker:TriggerFlickCombo()
        end)
        self:_makeQuickToggle(strikerRow, "STAMINA", "Striker.StaminaGuard", 5, self._strikerToggles)

        local gkRow = createRoleRow("GoalkeeperQuickRow")
        self:_makeQuickToggle(gkRow, "AUTO DIVE", "Goalkeeper.AutoDive", 1, self._gkToggles)
        self:_makeActionBtn(gkRow, "SMART DIVE", Color3.fromRGB(220, 92, 72), 2, function()
            self._ctx.Automation.Goalkeeper:TriggerSmartDive()
        end)
        self:_makeQuickToggle(gkRow, "THREAT", "Goalkeeper.PreShotThreatAlert", 3, self._gkToggles)
        self:_makeQuickToggle(gkRow, "ADVISOR", "Goalkeeper.DiveAdvisor", 4, self._gkToggles)
        self:_makeQuickToggle(gkRow, "CLEAR", "Goalkeeper.ClearGuard", 5, self._gkToggles)

        self._quickBar = bar
        self._strikerRow = strikerRow
        self._gkRow = gkRow
        self._janitor:Add(bar, "Destroy")
    end

    function QuickHud:Render()
        local uiCfg = self._ctx.Store:Get("UI")
        self._telemetryPill.Visible = uiCfg.ShowTelemetryStrip == true
        self._quickBar.Visible = uiCfg.ShowQuickBar == true

        local isGk = self._ctx.Match:IsGoalkeeper()
        self._isGk = isGk
        self._strikerRow.Visible = not isGk
        self._gkRow.Visible = isGk

        local ballSnap = self._ctx.Ball:GetSnapshot()
        local stamPct = math.round(self._ctx.Player:GetStamina() * 100)
        local roleTag = isGk and "GK" or "STRIKER"
        local statusTxt = isGk
            and self._ctx.Automation.Goalkeeper:GetStatus()
            or self._ctx.Automation.Striker:GetStatus()

        self._telemetryLabel.Text = string.format(
            "LOUIS HUB  [%s]  •  Ball %.0f st/s  •  Stam %d%%  •  %s",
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

--============================================================================
-- MODULE: UI/Dashboard (Louis Hub 4-Tab Panel + Config Save UI)
--============================================================================
LouisHub.Define("UI/Dashboard", function(Require)
    local Janitor = Require("Core/Janitor")
    local Theme = Require("UI/Theme")
    local Components = Require("UI/Components")

    local C = Theme.Colors
    local F = Theme.Fonts

    local Dashboard = {}
    Dashboard.__index = Dashboard

    function Dashboard.new(ctx, rootGui, toastManager)
        local self = setmetatable({
            _janitor = Janitor.new(),
            _ctx = ctx,
            _rootGui = rootGui,
            _toast = toastManager,
            _window = nil,
            _uiScale = nil,
            _tabs = {},
            _tabButtons = {},
            _activeTab = "STRIKER",
            _telemetryCardLbl = nil,
            _profileListLbl = nil,
        }, Dashboard)
        self:_build()
        return self
    end

    function Dashboard:_updateViewportScale()
        if not self._uiScale then
            return
        end
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        local userScale = math.clamp(self._ctx.Store:Get("UI.HudScale") or 1.0, 0.7, 1.35)
        local autoFit = 1.0
        if vp.Y < 500 or vp.X < 680 then
            autoFit = math.clamp(math.min(vp.Y / 470, vp.X / 540), 0.65, 1.0)
        end
        self._uiScale.Scale = userScale * autoFit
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
        pad.PaddingBottom = UDim.new(0, 12)
        pad.Parent = page

        local list = Instance.new("UIListLayout")
        list.SortOrder = Enum.SortOrder.LayoutOrder
        list.Padding = UDim.new(0, 6)
        list.Parent = page

        self._tabs[tabName] = page
        return page
    end

    function Dashboard:_build()
        local store = self._ctx.Store
        local win = Instance.new("Frame")
        win.Name = "LouisHub_Dashboard"
        win.AnchorPoint = Vector2.new(0.5, 0.5)
        win.Position = UDim2.fromScale(0.5, 0.5)
        win.Size = UDim2.fromOffset(476, 396)
        win.BackgroundColor3 = C.BgMain
        win.BackgroundTransparency = 0.06
        win.Visible = store:Get("UI.DashboardOpen") == true
        win.Parent = self._rootGui
        Components.Round(win, 12)
        Components.Stroke(win, C.Accent, 1.5, 0.25)

        local uiScale = Instance.new("UIScale")
        uiScale.Parent = win
        self._uiScale = uiScale
        self._window = win
        self._janitor:Add(win, "Destroy")

        -- Top Header (Draggable)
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

        local tabLayout = Instance.new("UIListLayout")
        tabLayout.FillDirection = Enum.FillDirection.Horizontal
        tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
        tabLayout.Padding = UDim.new(0, 6)
        tabLayout.Parent = tabBar

        local tabNames = { "STRIKER", "GOALKEEPER", "RADAR & 3D", "CONFIG" }
        for idx, tName in ipairs(tabNames) do
            local tb = Instance.new("TextButton")
            tb.Name = "Tab_" .. tName
            tb.LayoutOrder = idx
            tb.Size = UDim2.new(0.25, -5, 1, 0)
            tb.BackgroundColor3 = C.BgControl
            tb.AutoButtonColor = false
            tb.Font = F.Bold
            tb.TextSize = 11
            tb.TextColor3 = C.TextMuted
            tb.Text = tName
            tb.Parent = tabBar
            Components.Round(tb, 7)
            Components.Stroke(tb, C.Stroke, 1, 0.3)

            self._tabButtons[tName] = tb
            self._janitor:Connect(tb.MouseButton1Click, function()
                self:_switchTab(tName)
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

        --====================================================================
        -- TAB 1: STRIKER
        --====================================================================
        local pStriker = self:_createPage(content, "STRIKER")
        local o = 1
        local function nextOrder()
            o = o + 1
            return o
        end

        Components.SectionHeader(pStriker, "Auto Shoot & Smart Targeting", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Auto Shoot (When Carrying)", "Striker.AutoShoot", nextOrder(), "Otomatis tembak saat masuk jarak target")
        Components.Selector(pStriker, store, self._janitor, "Shot Mode", "Striker.ShotMode", { "SmartAuto", "Direct", "FlickBicycle" }, nextOrder())
        Components.Selector(pStriker, store, self._janitor, "Goal Placement", "Striker.ShotPlacement", { "SmartCorner", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "CenterLow" }, nextOrder())
        Components.Selector(pStriker, store, self._janitor, "Range Mode", "Striker.RangeMode", { "Smart", "Custom" }, nextOrder())
        Components.Slider(pStriker, store, self._janitor, pStriker, "Min Shoot Distance", "Striker.MinShootDistance", 0, 50, 1, " st", nextOrder())
        Components.Slider(pStriker, store, self._janitor, pStriker, "Max Shoot Distance", "Striker.MaxShootDistance", 20, 100, 1, " st", nextOrder())
        Components.Slider(pStriker, store, self._janitor, pStriker, "Quick Snap Distance", "Striker.QuickSnapDistance", 5, 25, 1, " st", nextOrder())
        Components.Selector(pStriker, store, self._janitor, "Power Mode", "Striker.PowerMode", { "Adaptive", "Full", "Manual" }, nextOrder())
        Components.Slider(pStriker, store, self._janitor, pStriker, "Manual Power %", "Striker.ManualPowerPercent", 30, 100, 1, "%", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Auto Curve Bypass", "Striker.AutoCurveBypass", nextOrder(), "Tendangan pisang otomatis lewati bek/barikade")
        Components.Toggle(pStriker, store, self._janitor, "Anti-Block Shot Gate", "Striker.AntiBlockGate", nextOrder(), "Tahan tembakan jika bek tepat di depan kaki")

        Components.SectionHeader(pStriker, "Auto Volley, Bicycle & Headbutt", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Auto Volley Shoot", "Striker.AutoVolley", nextOrder(), "Otomatis sambut bola umpan / flick ke gawang")
        Components.Selector(pStriker, store, self._janitor, "Volley Placement", "Striker.VolleyPlacement", { "SmartCorner", "TopLeft", "TopRight", "BottomLeft", "BottomRight", "CenterLow" }, nextOrder())
        Components.Slider(pStriker, store, self._janitor, pStriker, "Volley Max Distance", "Striker.VolleyMaxDistance", 20, 100, 1, " st", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Allow Bicycle Shot", "Striker.AllowBicycleShot", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Auto Jump for Bicycle", "Striker.AutoJumpForBicycle", nextOrder(), "Lompat otomatis saat bola tinggi datang")
        Components.Toggle(pStriker, store, self._janitor, "Allow Headbutt", "Striker.AllowHeadbutt", nextOrder())

        Components.SectionHeader(pStriker, "Dribble Counter, Pass & Stamina", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Auto Dribble (Counter-Tackle)", "Striker.AutoDribble", nextOrder(), "Otomatis dodge saat musuh slide tackle ke arahmu")
        Components.Slider(pStriker, store, self._janitor, pStriker, "Dribble Trigger Range", "Striker.DribbleTriggerDistance", 8, 30, 1, " st", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Only Facing Me", "Striker.DribbleOnlyFacingMe", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Pass Lane Radar", "Striker.PassLaneRadar", nextOrder(), "Sorot rekan setim dengan jalur umpan terbersih")
        Components.Toggle(pStriker, store, self._janitor, "Curve & Endpoint Guide", "Striker.CurveGuide", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Stamina Guard (Anti-Exhaust)", "Striker.StaminaGuard", nextOrder(), "Putus sprint sebelum 0% agar tidak terkunci 100%")
        Components.Slider(pStriker, store, self._janitor, pStriker, "Stop Sprint At %", "Striker.StaminaFloorPercent", 3, 35, 1, "%", nextOrder())
        Components.Toggle(pStriker, store, self._janitor, "Tackle Reach Ring (Off-Ball)", "Striker.TackleReachRing", nextOrder())

        --====================================================================
        -- TAB 2: GOALKEEPER
        --====================================================================
        local pGk = self:_createPage(content, "GOALKEEPER")
        o = 1
        Components.SectionHeader(pGk, "Shot Threat & Dive Assist", nextOrder())
        Components.Toggle(pGk, store, self._janitor, "Pre-Shot Threat Alert", "Goalkeeper.PreShotThreatAlert", nextOrder(), "Prediksi arah bidikan saat striker lawan charging")
        Components.Toggle(pGk, store, self._janitor, "8-Way Dive Advisor", "Goalkeeper.DiveAdvisor", nextOrder(), "Tampilkan panah arah dive terbaik & tinggi legal")
        Components.Toggle(pGk, store, self._janitor, "Auto Dive Save", "Goalkeeper.AutoDive", nextOrder(), "Otomatis dive saat bola benar-benar menuju gawang")
        Components.Toggle(pGk, store, self._janitor, "Auto Jump High Ball", "Goalkeeper.AutoJumpHighBall", nextOrder())
        Components.Slider(pGk, store, self._janitor, pGk, "Min Ball Speed", "Goalkeeper.DiveReactionMinSpeed", 10, 60, 1, " st/s", nextOrder())
        Components.Slider(pGk, store, self._janitor, pGk, "Max Dive Reach Miss", "Goalkeeper.MaxDiveMissStuds", 4, 24, 1, " st", nextOrder())

        Components.SectionHeader(pGk, "Goalkeeper Distribution & Zone", nextOrder())
        Components.Toggle(pGk, store, self._janitor, "Clear Guard & Safe Pass", "Goalkeeper.ClearGuard", nextOrder(), "Pantau timer forced-clear & rekan bebas")
        Components.Toggle(pGk, store, self._janitor, "GK Zone Badge", "Goalkeeper.GKZoneBadge", nextOrder())
        Components.Button(pGk, self._janitor, "Trigger Smart Dive Now", C.AccentDark, C.TextPrimary, nextOrder(), function()
            self._ctx.Automation.Goalkeeper:TriggerSmartDive()
        end)

        --====================================================================
        -- TAB 3: RADAR & 3D
        --====================================================================
        local pVis = self:_createPage(content, "RADAR & 3D")
        o = 1
        Components.SectionHeader(pVis, "2D Tactical Pitch Radar", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Enable 2D Radar", "Visuals.Radar2DEnabled", nextOrder())
        Components.Slider(pVis, store, self._janitor, pVis, "Radar Size", "Visuals.RadarSize", 120, 250, 4, " px", nextOrder())
        Components.Slider(pVis, store, self._janitor, pVis, "Radar Opacity", "Visuals.RadarOpacity", 0.3, 1.0, 0.05, "", nextOrder())

        Components.SectionHeader(pVis, "3D World Trajectory", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "3D Ball Trajectory Arc", "Visuals.Trajectory3DEnabled", nextOrder())
        Components.Slider(pVis, store, self._janitor, pVis, "Max Bounce Preview", "Visuals.TrajectoryMaxBounces", 0, 3, 1, "", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Rebound Drop Marker", "Visuals.ShowReboundMarker", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Goal Target 3D Marker", "Visuals.ShowGoalTargetMarker", nextOrder())

        Components.SectionHeader(pVis, "HUD Layout & Controls", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Show Quick Action Bar", "UI.ShowQuickBar", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Show Top Telemetry Pill", "UI.ShowTelemetryStrip", nextOrder())
        Components.Toggle(pVis, store, self._janitor, "Lock HUD Dragging", "UI.HudLocked", nextOrder())
        Components.Slider(pVis, store, self._janitor, pVis, "Dashboard Scale", "UI.HudScale", 0.7, 1.35, 0.05, "x", nextOrder())

        --====================================================================
        -- TAB 4: CONFIG & TELEMETRY
        --====================================================================
        local pCfg = self:_createPage(content, "CONFIG")
        o = 1
        Components.SectionHeader(pCfg, "Live Telemetry", nextOrder())

        local telBox = Instance.new("Frame")
        telBox.LayoutOrder = nextOrder()
        telBox.Size = UDim2.new(1, 0, 0, 68)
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

        Components.SectionHeader(pCfg, "Config Save / Load (JSON)", nextOrder())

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
        cycleBtn.Text = "LIST PROFILES"
        cycleBtn.Parent = profBox
        Components.Round(cycleBtn, 6)

        local profListLbl = Instance.new("TextLabel")
        profListLbl.LayoutOrder = nextOrder()
        profListLbl.Size = UDim2.new(1, 0, 0, 18)
        profListLbl.BackgroundTransparency = 1
        profListLbl.Font = F.Regular
        profListLbl.TextSize = 10
        profListLbl.TextXAlignment = Enum.TextXAlignment.Left
        profListLbl.TextColor3 = C.TextMuted
        profListLbl.Text = "Saved: " .. table.concat(store:ListProfiles(), ", ")
        profListLbl.Parent = pCfg
        self._profileListLbl = profListLbl

        self._janitor:Connect(cycleBtn.MouseButton1Click, function()
            local list = store:ListProfiles()
            profListLbl.Text = "Saved: " .. table.concat(list, ", ")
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

        Components.Button(pCfg, self._janitor, "Save Config", C.AccentDark, C.TextPrimary, nextOrder(), function()
            local okSave, savedName = store:SaveConfig(profInput.Text)
            profInput.Text = savedName
            profListLbl.Text = "Saved: " .. table.concat(store:ListProfiles(), ", ")
            self._toast:Push((okSave and "Saved profile: " or "Saved in memory: ") .. savedName, C.Success)
        end)

        Components.Button(pCfg, self._janitor, "Load Config", C.BgControl, C.TextPrimary, nextOrder(), function()
            local okLoad, res = store:LoadConfig(profInput.Text)
            if okLoad then
                profInput.Text = res
                self._toast:Push("Loaded profile: " .. res, C.Accent)
            else
                self._toast:Push("Load failed: " .. tostring(res), C.Danger)
            end
        end)

        Components.Button(pCfg, self._janitor, "Delete Profile", C.BgControl, C.Warning, nextOrder(), function()
            local okDel, err = store:DeleteProfile(profInput.Text)
            profListLbl.Text = "Saved: " .. table.concat(store:ListProfiles(), ", ")
            if okDel then
                profInput.Text = store:Get("Meta.ActiveProfile") or "Default"
                self._toast:Push("Profile deleted", C.Warning)
            else
                self._toast:Push(tostring(err), C.Danger)
            end
        end)

        Components.Button(pCfg, self._janitor, "Reset Default Settings", C.BgControl, C.TextPrimary, nextOrder(), function()
            store:ResetToDefaults()
            self._toast:Push("Config reset to defaults", C.Warning)
        end)

        Components.Toggle(pCfg, store, self._janitor, "Auto-Save Config", "Meta.AutoSave", nextOrder())
        Components.Toggle(pCfg, store, self._janitor, "Auto-Load on Startup", "Meta.AutoLoad", nextOrder())

        Components.SectionHeader(pCfg, "Keybinds", nextOrder())
        Components.Keybind(pCfg, store, self._janitor, "Toggle Louis Hub Menu", "UI.ToggleKey", nextOrder())
        Components.Keybind(pCfg, store, self._janitor, "Striker Flick Combo", "Striker.FlickComboKey", nextOrder())
        Components.Keybind(pCfg, store, self._janitor, "Goalkeeper Smart Dive", "Goalkeeper.SmartDiveKey", nextOrder())

        Components.SectionHeader(pCfg, "Session", nextOrder())
        Components.Button(pCfg, self._janitor, "UNLOAD LOUIS HUB", Color3.fromRGB(130, 32, 38), C.TextPrimary, nextOrder(), function()
            LouisHub.Destroy()
        end)

        self:_switchTab("STRIKER")
        self:_updateViewportScale()

        self._janitor:Add(store:OnChanged("UI.HudScale", function()
            self:_updateViewportScale()
        end))
        self._janitor:Add(store:OnChanged("UI.DashboardOpen", function(open)
            self._window.Visible = open == true
        end))
        self._janitor:Add(store:OnChanged("UI.HudOpacity", function(alpha)
            local a = math.clamp(alpha or 0.92, 0.4, 1)
            self._window.BackgroundTransparency = 1 - a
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
        local stats = self._ctx.Scheduler:GetStats()
        local ballSnap = self._ctx.Ball:GetSnapshot()
        local role = self._ctx.Match:GetRoleName()
        local zoneTxt = "-"
        local sol = self._ctx.Engines.GoalSolver:GetLastSolution()
        if sol and sol.Zone then
            zoneTxt = string.format("%s (%.0f st)", tostring(sol.Zone.Zone), sol.Zone.Distance or 0)
        end
        local fileMode = self._ctx.Store:IsFilePersistenceAvailable() and "Disk JSON" or "Memory Only"

        self._telemetryCardLbl.Text = string.format(
            "Role: %s  |  Team: %s  |  Persistence: %s\nBall: %s (%.1f st/s)  |  Shot Zone: %s\nHeartbeat: %.2f ms  |  Render: %.2f ms  |  Guard: Active",
            role,
            tostring(self._ctx.Match:GetLocalTeamName() or "None"),
            fileMode,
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

--============================================================================
-- BOOTSTRAP PART 4 UI + GLOBAL KEYBIND
--============================================================================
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
toastManager:Push("Suite Loaded (" .. ctx.Match:GetRoleName() .. ")", Color3.fromRGB(64, 196, 255), 3.0)
print("[LouisHub] Part 4 initialized — Louis Hub Illegal Soccer Suite is ready! Press " .. tostring(ctx.Store:Get("UI.ToggleKey")) .. " or tap MENU.")
