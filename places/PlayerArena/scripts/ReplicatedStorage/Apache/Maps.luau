--!strict
-- The map rotation, in order. Id = the map Model's name (one sits in Workspace, the rest wait in ServerStorage.Maps);
-- its M-screen data is Apache["MapData_" .. Id], or Apache.MapData when there is none.
-- To add a map: put its Model in ServerStorage.Maps (with a TeamSpawns folder of team-coloured SpawnLocations) and list it here.
return {
	Minutes = 10, -- time on each map
	List = {
		{ Id = "LiegeDuel", Name = "Le Bief" },
		{ Id = "Foundry", Name = "The Foundry" },
	},
}
