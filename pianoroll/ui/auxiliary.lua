return function(modules)
    local module = modules.auxiliaryUi

    --viewbuilder for preferences and set scale
    module.vbp = renoise.ViewBuilder()

    module.vbc = renoise.ViewBuilder

    module.vbwp = module.vbp.views

    module.dialogVars = {
        setScaleObj = nil,
        setScaleContent = nil,

        penSettingsObj = nil,
        penSettingsContent = nil,
        preferencesObj = nil,
        preferencesContent = nil,
        preferencesWasShown = false
    }
end
