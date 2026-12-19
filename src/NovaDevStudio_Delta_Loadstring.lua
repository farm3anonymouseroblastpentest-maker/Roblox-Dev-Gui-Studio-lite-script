-- NOVA Dev GUI Studio Lite - Delta loader
-- Loads the maintained script from the delta-studio-lite branch.
local sourceUrl = "https://raw.githubusercontent.com/farm3anonymouseroblastpentest-maker/Roblox-Dev-Gui-Studio-lite-script/delta-studio-lite/src/NovaDevStudio_Delta.lua"
local ok, source = pcall(function()
    return game:HttpGet(sourceUrl)
end)
if not ok or type(source) ~= "string" or source == "" then
    warn("[NOVA] Could not download the NOVA script: " .. tostring(source))
    return
end
local compile, compileError = loadstring(source)
if type(compile) ~= "function" then
    warn("[NOVA] Could not compile the NOVA script: " .. tostring(compileError))
    return
end
local runOk, runError = pcall(compile)
if not runOk then
    warn("[NOVA] Script stopped with an error: " .. tostring(runError))
end
