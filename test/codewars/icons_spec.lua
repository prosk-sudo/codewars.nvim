-- codewars.icons: the checkmark icons of the kata list, their defaults and the user's overrides.
describe("icons", function()
    local config = require("codewars.config")
    local saved_user_icons, saved_module

    --- A fresh module, since icons.get() keeps the first result.
    local function fresh_icons()
        package.loaded["codewars.icons"] = nil
        return require("codewars.icons").get()
    end

    before_each(function()
        saved_user_icons, saved_module = config.user.icons, package.loaded["codewars.icons"]
    end)

    after_each(function()
        config.user.icons = saved_user_icons
        package.loaded["codewars.icons"] = saved_module
    end)

    it("draws a kata solved only in other languages as the outline of the solved checkmark", function()
        config.user.icons = nil
        local icons = fresh_icons()
        assert.are.equal("\u{f058}", icons.completed)
        assert.are.equal("\u{f05d}", icons.completed_other)
    end)

    it("takes the user's own icon for it", function()
        config.user.icons = { completed_other = "o" }
        local icons = fresh_icons()
        assert.are.equal("o", icons.completed_other)
        assert.are.equal("\u{f058}", icons.completed)
    end)
end)
