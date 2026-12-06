-- =============================================================================
--  3) SNOW  -- server just tells clients to start; exclusions live on client
-- =============================================================================
RMU = RMU or {}
util.AddNetworkString("rmu_snow")

function RMU.InitWeather()
    if not RMU.Snow.Enabled then return end
    net.Start("rmu_snow")
        net.WriteBool(true)
        net.WriteFloat(RMU.Snow.Density or 1)
    net.Broadcast()
end
