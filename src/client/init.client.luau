task.spawn(function()
    require(script.Controllers.PreTutorialIntroController).Init()
end)

-- Mobile input and inventory UI subscribe before unrelated controllers can yield.
for _, controller in
    {
        script.Controllers.SprintController,
        script.Controllers.CarryInputController,
        script.Controllers.HotbarController,
        script.Controllers.TasksController,
        script.Controllers.SmoothieRevealController,
    }
do
    task.spawn(function()
        require(controller).Init()
    end)
end
-- Wings input and shop initialize independently of yielding controllers.
task.spawn(function()
    require(script.Controllers.WingsController).Init()
end)
task.spawn(function()
    require(script.Controllers.WingsShopAdapter).Init()
end)
task.spawn(function()
    require(script.Controllers.IceGunShopAdapter).Init()
end)
task.spawn(function()
    require(script.Controllers.CashBoostShopAdapter).Init()
end)
require(game:GetService("ReplicatedStorage").Shared.ClaimProfile).InitClient(require(script.UI.UIRegistry))
require(script.Controllers.WorldStrokeController).Init()
require(script.Controllers.LockBaseVisibilityController).Init()
require(script.Controllers.LuckyBlockPresentationController).Init()
require(script.Controllers.LuckyBlockRouletteController).Init()
require(script.Controllers.LuckyBlockHudController).Init()
-- Combat presentation registers independently of yielding menu controllers.
require(script.Controllers.CharacterStatusOutlineController).Init()
task.spawn(function()
    require(script.Controllers.IceShotgunPresentationController).Init()
end)
-- Weapon input must not wait for unrelated UI/remote initialization.
task.spawn(function()
    require(script.Controllers.IceGunController).Init()
end)
-- Register independently of yielding menu/remote initialization.
task.spawn(function()
    require(script.Controllers.IceGunDisplayController).Init()
end)
require(script.Controllers.TutorialGleamController).Init()
require(script.Controllers.TutorialHintController).Init()
require(script.Controllers.TutorialAlertController).Init()
-- Subscribe to committed claims before other controller initialization can yield.
require(script.Controllers.StandIdentityController).Init()
task.spawn(function()
    require(script.Controllers.StandInviteController).Init()
end)
require(script.Controllers.GameplayAudioController).Init()
require(script.Controllers.SmoothiePickupPromptController).Init()
require(script.Controllers.InteractionPromptController).Init()
require(script.Controllers.CustomerOrderController).Init()
require(script.Controllers.CashRewardController).Init()
require(script.Controllers.IngredientPickupPromptController).Init()
task.spawn(function()
    require(script.Controllers.IngredientSpawnDisplayController).Init()
end)
require(script.Controllers.WorldTextController).Init()
require(script.Controllers.JackedNoobResponseController).Init()
require(script.Controllers.FarmPresentationController).Init()
local GameplayPresentationController = require(script.Controllers.GameplayPresentationController)
GameplayPresentationController.Init()
require(script.Controllers.BlenderStatusDistanceController).Init()
require(script.Controllers.TurbineCameraController).Init()
require(script.Controllers.FilmCamController).Init()
require(script.Controllers.RareIngredientPresentationController).Init()

require(script.Controllers.StashPromptController).Init()

require(script.Controllers.UpgradesController).Init()
require(script.Controllers.SettingsController).Init()

require(script.Controllers.SessionInteractionController).Init()

require(script.Controllers.PlotIdentityController).Init()

require(script.Controllers.BatController).Init()
require(script.Controllers.IngredientHoldController).Init()

require(script.Controllers.StashExpansionController).Init()
require(script.Controllers.RipenessPresentationController).Init()
require(script.Controllers.ScrapbookController).Init()
require(script.Controllers.RespawnPresentationController).Init()

require(script.Controllers.MuncherPresentationController).Init()

require(script.Controllers.UnstuckController).Init()
