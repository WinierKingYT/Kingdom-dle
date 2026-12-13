--!strict
-- V05PrototypeHUD.client.luau
-- R21: Thin Studio-only entry point mounting the Crownwood V0.5 layered GUI system
-- (CrownwoodApp) against isolated V05TestRemotes. Mounted ONLY by v05_test.project.json.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("V05TestRemotes")
local dispatchRemote = remotes:WaitForChild("DispatchAction") :: RemoteFunction
local snapshotRemote = remotes:WaitForChild("SnapshotUpdated") :: RemoteEvent

local CrownwoodApp = require(script.Parent:WaitForChild("CrownwoodUI"):WaitForChild("CrownwoodApp"))
CrownwoodApp.Mount(playerGui, dispatchRemote, snapshotRemote)
