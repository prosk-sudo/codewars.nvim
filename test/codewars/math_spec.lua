local math_ = require("codewars-ui.math")
local markdown = require("codewars-ui.markdown")

describe("math.to_text", function()
    it("renders fractions, roots and scripts as readable text", function()
        assert.equals("(x_A + x_B + x_C)/3", math_.to_text("\\frac{x_A + x_B + x_C}{3}"))
        assert.equals("1/2", math_.to_text("\\frac{1}{2}"))
        assert.equals("x² + y²", math_.to_text("x^2 + y^2"))
        assert.equals("aᵢ₊₁", math_.to_text("a_{i+1}"))
        assert.equals("2ⁿ⁺¹", math_.to_text("2^{n+1}"))
        assert.equals("x^(y+Q)", math_.to_text("x^{y+Q}"))
        assert.equals("√(n+1)", math_.to_text("\\sqrt{n+1}"))
        assert.equals("³√8", math_.to_text("\\sqrt[3]{8}"))
    end)

    it("maps symbols and keeps unknown commands readable", function()
        assert.equals("α ≤ β · ∞", math_.to_text("\\alpha \\le \\beta \\cdot \\infty"))
        assert.equals("∑ᵢ₌₁ⁿ i", math_.to_text("\\sum_{i=1}^{n} i"))
        assert.equals("ℕ → ℝ", math_.to_text("\\mathbb{N} \\to \\mathbb{R}"))
        assert.equals("(a + b)", math_.to_text("\\left( a + b \\right)"))
        assert.equals("foo(x)", math_.to_text("\\foo(x)"))
        assert.equals("gcd(a, b) mod n", math_.to_text("\\gcd(a,\\,b) \\bmod n"))
    end)

    it("turns \\\\ into line breaks", function()
        assert.equals("a = 1\nb = 2", math_.to_text("a = 1 \\\\ b = 2"))
    end)
end)

describe("markdown.from_html math", function()
    it("renders a $$ block with line breaks as a fenced block", function()
        local out = markdown.from_html("Centroid:\n$$\nx_O = \\frac{x_A + x_B + x_C}{3}\n\\\\\ny_O = \\frac{y_A + y_B + y_C}{3}\n$$\nDone.")
        assert.truthy(out:find("```\nx_O = (x_A + x_B + x_C)/3\ny_O = (y_A + y_B + y_C)/3\n```", 1, true))
        assert.truthy(out:find("Centroid:", 1, true) and out:find("Done.", 1, true))
    end)

    it("renders a ```math fence the same way and leaves other fences alone", function()
        local out = markdown.from_html("```math\nn^2 \\le m\n```\n```python\nprice = \"$5\"\n```")
        assert.truthy(out:find("```\nn² ≤ m\n```", 1, true))
        assert.truthy(out:find('price = "$5"', 1, true))
    end)

    it("renders inline math as a code span and leaves prices alone", function()
        assert.equals("Area is `π · r²` here.", markdown.from_html("Area is $\\pi \\cdot r^2$ here."))
        assert.equals("It costs $5 and $10.", markdown.from_html("It costs $5 and $10."))
        assert.equals("Use `$HOME`.", markdown.from_html("Use `$HOME`."))
    end)

    it("renders math written inside a code span, as Codewars does", function()
        local out = markdown.from_html(table.concat({
            "* `$\\text{Min} = \\dfrac{ \\text{Age} } {2} + 7$`",
            "* `$\\text{Max} = 2 \\cdot (\\text{Age - 7})$`",
            "* `$\\text{Minimum age} \\le \\text{Your age} \\le \\text{Maximum age}$`",
        }, "\n"))
        assert.equals(table.concat({
            "* `Min = Age/2 + 7`",
            "* `Max = 2 · (Age - 7)`",
            "* `Minimum age ≤ Your age ≤ Maximum age`",
        }, "\n"), out)
        assert.equals("`x²`", markdown.from_html("`$x^2$`"))
    end)
end)

-- Math in a run of two or three backticks. The expected values for the
-- inputs that must not change are what the code before the pre-pass gave.
describe("markdown.from_html math in ``$…$`` and ```$…$``` spans", function()
    local uv = vim.uv or vim.loop

    it("renders the Twins description, not the rest of it as raw code", function()
        local src = table.concat({
            "The aging factor of Jack is:",
            "",
            "```$ \\alpha = {\\sqrt {1-v^{2}/c^{2}}} $```",
            "",
            "Where `$v$` is the velocity and `$c$` is the speed of light.",
            "",
            "So while the time passed on Earth for Jill is ```$t$```, the time passed for Jack is  ```$ \\alpha ⋅ t $```",
        }, "\n")
        assert.equals(table.concat({
            "The aging factor of Jack is:",
            "",
            "`α = √(1-v²/c²)`",
            "",
            "Where `v` is the velocity and `c` is the speed of light.",
            "",
            "So while the time passed on Earth for Jill is `t`, the time passed for Jack is  `α ⋅ t`",
        }, "\n"), markdown.from_html(src))
    end)

    it("turns a double- or triple-backtick span into one code span", function()
        assert.equals("`x²`", markdown.from_html("``$ x^2 $``"))
        assert.equals("`t`", markdown.from_html("```$t$```"))
        assert.equals("`v`", markdown.from_html("`$v$`"))
        assert.equals("see `x²` and `y²`.", markdown.from_html("see ``$x^2$`` and ```$y^2$```."))
    end)

    it("leaves a span inside another span as the code before the pre-pass did", function()
        assert.equals("``$ a ```x``` b $``", markdown.from_html("``$ a ```$x$``` b $``"))
        assert.equals("``$ a `x` b $``", markdown.from_html("``$ a `$x$` b $``"))
        -- The span after the outer one is on its own again.
        assert.equals("``$ a ```x``` b $`` and `y`", markdown.from_html("``$ a ```$x$``` b $`` and ``$ y $``"))
    end)

    it("leaves a span that sits in an unclosed or enclosing code span", function()
        assert.equals("`$a ``$ x $`` b$`", markdown.from_html("`$a ``$ x $`` b$`"))
        assert.equals("`example ``$ x $`` here`", markdown.from_html("`example ``$ x $`` here`"))
        assert.equals("``a ```x``` b``", markdown.from_html("``a ```$x$``` b``"))
        assert.equals("``` x ```$ y $``` `", markdown.from_html("``` x ```$ y $``` `"))
        assert.equals("a ` stray and ``$ x^2 $``", markdown.from_html("a ` stray and ``$ x^2 $``"))
        assert.equals("a ` stray and ``x²``", markdown.from_html("a ` stray and ``$x^2$``"))
    end)

    it("counts backtick runs on the span's own line, and only balanced ones before it", function()
        assert.equals("a ` stray\n`x²`", markdown.from_html("a ` stray\n``$ x^2 $``"))
        assert.equals(
            "a ` stray ``$ x $``\n`y²`",
            markdown.from_html("a ` stray ``$ x $``\n``$ y^2 $``"))
        assert.equals("`a` and `x²` and `y²`", markdown.from_html("`a` and ``$ x^2 $`` and ```$ y^2 $```"))
        assert.equals(
            "`a` `x²` `y` ```b``` ````z````",
            markdown.from_html("`a` ```$ x^2 $``` ``$ y $`` ```b``` ````$z$````"))
    end)

    it("leaves a span with a carriage return in the body as before", function()
        assert.equals("``$ x\ry $``", markdown.from_html("``$ x\ry $``"))
        assert.equals("```$ x\ry $```", markdown.from_html("```$ x\ry $```"))
        assert.equals("``x\ry``", markdown.from_html("``$x\ry$``"))
    end)

    it("keeps a fence after a converted span as code", function()
        assert.equals("`x`\n```sh\necho $y$\n```", markdown.from_html("``$x$``\n```sh\necho $y$\n```"))
    end)

    it("applies the price guard to the trimmed body", function()
        assert.equals("`5 and`", markdown.from_html("``$5 and $``"))
    end)

    it("leaves a run that is part of a longer run, or unequal at its ends", function()
        assert.equals("````x````", markdown.from_html("````$x$````"))
        assert.equals("````x```", markdown.from_html("````$x$```"))
        assert.equals("```x````", markdown.from_html("```$x$````"))
        assert.equals("``x```", markdown.from_html("``$x$```"))
        assert.equals("```x``", markdown.from_html("```$x$``"))
    end)

    it("leaves fences, code spans and prices as before", function()
        assert.equals("```sh\necho $x$\n```", markdown.from_html("```sh\necho $x$\n```"))
        assert.equals("\n```\nn² ≤ m\n```\n", markdown.from_html("```math\nn^2 \\le m\n```"))
        assert.equals("  ```\n  echo $x$\n  ```", markdown.from_html("  ```\n  echo $x$\n  ```"))
        assert.equals("`$HOME`", markdown.from_html("`$HOME`"))
        assert.equals("costs $5 and $10", markdown.from_html("costs $5 and $10"))
    end)

    it("leaves a span that is not math, or has a newline, `$` or backtick in the body", function()
        assert.equals("``$5$``", markdown.from_html("``$5$``"))
        assert.equals("```$ $```", markdown.from_html("```$ $```"))
        assert.equals("``$x\ny$``", markdown.from_html("``$x\ny$``"))
        assert.equals("```a`b$``", markdown.from_html("``$a$b$``"))
        assert.equals("``x` y", markdown.from_html("``$x$` y"))
    end)

    it("falls back to the original text when the body cannot be converted", function()
        -- A byte that is not UTF-8 makes the converter raise. The leading space
        -- keeps the single-backtick path from touching the span as well.
        local src = "``$ x\255y $``"
        local ok, out = pcall(markdown.from_html, src)
        assert.is_true(ok, tostring(out))
        assert.equals(src, out)
    end)

    -- A formula of 1024 bytes or less converts; a longer one is left as written.
    local function flat(bytes) return ("x^2+"):rep(bytes / 4) end

    it("converts a flat formula up to the size cap", function()
        for _, bytes in ipairs({ 1000, 1024 }) do
            assert.equals("`" .. ("x²+"):rep(bytes / 4) .. "`", markdown.from_html("``$ " .. flat(bytes) .. " $``"))
        end
    end)

    it("leaves a body past the size cap as written", function()
        local src = "``$ " .. flat(1024) .. "x $``"
        assert.equals(src, markdown.from_html(src))
        local nested = "``$ " .. ("\\sqrt{"):rep(800) .. "x" .. ("}"):rep(800) .. " $``"
        assert.equals(nested, markdown.from_html(nested))
    end)

    local function best_ms(src)
        local best = math.huge
        for _ = 1, 3 do
            collectgarbage()
            local started = uv.hrtime()
            markdown.from_html(src)
            best = math.min(best, (uv.hrtime() - started) / 1e6)
        end
        return best
    end

    -- Linear is 2, quadratic 4; the floor keeps timer noise out of the ratio.
    local function assert_doubles_in_time(shape, small_n, large_n)
        local small, large = best_ms(shape(small_n)), best_ms(shape(large_n))
        assert.is_true(large < 3 * math.max(small, 2),
            ("%d took %.1f ms but %d took %.1f ms"):format(small_n, small, large_n, large))
    end

    it("costs time linear in the length of a span, closed or not", function()
        for _, shape in ipairs({
            function(n) return ("``$ a"):rep(n) end,
            function(n) return ("```$ a"):rep(n) end,
            function(n) return "``$" .. ("a "):rep(n) end,
            function(n) return ("``$"):rep(n) .. " text" end,
            -- A closed span whose body is mostly blanks, for the trim.
            function(n) return "``$a" .. (" "):rep(n) .. "b$``" end,
            function(n) return "``$" .. (" "):rep(n) .. "$``" end,
        }) do
            assert_doubles_in_time(shape, 20000, 40000)
        end
    end)

    it("costs time linear in the number of spans on one line", function()
        assert_doubles_in_time(function(n) return ("``$ x $`` "):rep(n) end, 5000, 10000)
        assert_doubles_in_time(function(n) return ("` ``$ x $`` "):rep(n) end, 5000, 10000)
    end)

    it("does not stall on a deeply nested \\sqrt in a padded span", function()
        assert_doubles_in_time(function(n)
            return "``$ " .. ("\\sqrt{"):rep(n) .. "x" .. ("}"):rep(n) .. " $``"
        end, 400, 800)
    end)
end)
