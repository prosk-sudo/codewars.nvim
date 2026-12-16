local safe_name = require("codewars.safe_name")

describe("safe_name.is_slug", function()
    it("accepts ASCII letters, digits, '_' and '-'", function()
        for _, slug in ipairs({ "valid-braces", "Snake_case-9", "a", "7", "_", "-", string.rep("a", 24) }) do
            assert.is_true(safe_name.is_slug(slug), slug)
        end
    end)

    it("rejects a separator, a dot, or anything that could climb out of a directory", function()
        for _, slug in ipairs({ "../evil", "a/b", "..", ".", "a\\b", "a.b", "/a", "a/", "~", "a:b", "C:\\x" }) do
            assert.is_false(safe_name.is_slug(slug), slug)
        end
    end)

    it("rejects the empty string, whitespace, control characters and non-ASCII letters", function()
        for _, slug in ipairs({ "", " ", "a b", "a\n", "\na", "a\0b", "a\tb", "caf\195\169", "\226\128\174a" }) do
            assert.is_false(safe_name.is_slug(slug), vim.inspect(slug))
        end
    end)

    it("rejects what is not a string", function()
        for _, value in ipairs({ 1, true, {} }) do
            assert.is_false(safe_name.is_slug(value))
        end
        assert.is_false(safe_name.is_slug(nil))
    end)
end)

describe("safe_name.kata_key", function()
    local HEX = "5977618080ef220766000022"

    it("is the slug when it can name a file", function()
        assert.are.equal("multiply", safe_name.kata_key({ slug = "multiply", id = HEX }))
    end)

    it("is the id when the slug cannot, as for USD => CNY", function()
        assert.are.equal(HEX, safe_name.kata_key({ slug = "usd-equals->-cny", id = HEX }))
        assert.are.equal(HEX, safe_name.kata_key({ id = HEX }))
        assert.are.equal(HEX, safe_name.kata_key({ slug = false, id = HEX }))
    end)

    it("is nil when neither can", function()
        assert.is_nil(safe_name.kata_key({ slug = "../evil", id = "../x" }))
        assert.is_nil(safe_name.kata_key({}))
    end)
end)

describe("safe_name.is_file_name", function()
    it("accepts <slug>.<extension>", function()
        for _, name in ipairs({ "valid-braces.py", "5264d2b162488dc400000001.js", "a_b-c.cpp", "x.7z" }) do
            assert.is_true(safe_name.is_file_name(name), name)
        end
    end)

    it("rejects a separator, '..', a missing or extra extension and an empty part", function()
        local bad = {
            "../x.py", "a/b.py", "/etc/x.py", "..\\x.py", "a\\b.py", "x..py", "x.y.py", ".py", "x.",
            "x", "", "x.py/", "x.py\n", "x .py", "x.p y", ".hidden.py",
        }
        for _, name in ipairs(bad) do
            assert.is_false(safe_name.is_file_name(name), vim.inspect(name))
        end
    end)

    it("rejects what is not a string", function()
        assert.is_false(safe_name.is_file_name(nil))
        assert.is_false(safe_name.is_file_name(1))
        assert.is_false(safe_name.is_file_name({}))
    end)
end)

describe("safe_name.is_rel_path", function()
    it("accepts a relative path of plain parts, dots inside a name included", function()
        for _, path in ipairs({ "x.py", "python/x.py", "kyu-6/rust/x.v2.rs", "a_b/c-d/e" }) do
            assert.is_true(safe_name.is_rel_path(path), path)
        end
    end)

    it("rejects an absolute path, '.', '..', an empty part and anything else", function()
        local bad = {
            "", "/x.py", "~/x.py", "../x.py", "a/../x.py", "./x.py", "a/./x.py", "a//x.py", "a/x.py/",
            "a b/x.py", "a/$HOME/x.py", "a\\x.py", "x.py\n",
        }
        for _, path in ipairs(bad) do
            assert.is_false(safe_name.is_rel_path(path), vim.inspect(path))
        end
    end)

    it("rejects what is not a string", function()
        assert.is_false(safe_name.is_rel_path(nil))
        assert.is_false(safe_name.is_rel_path(1))
    end)
end)

describe("safe_name.is_solution_path", function()
    it("accepts a safe path ending in <name>.<ext>, dots in the name included", function()
        for _, path in ipairs({ "x.py", "python/x.py", "kyu-6/rust/x.v2.rs", "a.b/x..py" }) do
            assert.is_true(safe_name.is_solution_path(path), path)
        end
        assert.is_true(safe_name.is_solution_path("kyu-6/rust/x.v2.rs", "rs"))
    end)

    it("rejects a hidden file, a name without extension, another extension and an unsafe path", function()
        local bad = {
            ".py", "..py", ".x.py", "python/.py", "python/..py", "x", "python/x", "x.", "x.py-1",
            "../x.py", "/x.py", "~/x.py", "a//x.py", "python/x.py/", "", ".",
        }
        for _, path in ipairs(bad) do
            assert.is_false(safe_name.is_solution_path(path), vim.inspect(path))
        end
        assert.is_false(safe_name.is_solution_path("x.py", "rb"))
        assert.is_false(safe_name.is_solution_path("x.pyc", "py"))
    end)

    it("rejects what is not a string", function()
        assert.is_false(safe_name.is_solution_path(nil))
        assert.is_false(safe_name.is_solution_path(1, "py"))
    end)
end)
