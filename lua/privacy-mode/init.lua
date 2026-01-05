local M = {}

M.enabled = false
M.realtime = false -- Option for real-time encoding in insert mode
local augroup = nil

-- ROT13 encoding function
local function rot13(str)
    local result = {}
    for i = 1, #str do
        local char = str:sub(i, i)
        local byte = string.byte(char)

        if byte >= 65 and byte <= 90 then -- A-Z
            byte = ((byte - 65 + 13) % 26) + 65
        elseif byte >= 97 and byte <= 122 then -- a-z
            byte = ((byte - 97 + 13) % 26) + 97
        end

        table.insert(result, string.char(byte))
    end
    return table.concat(result)
end

-- ROT13 a single character
local function rot13_char(char)
    local byte = string.byte(char)

    if byte >= 65 and byte <= 90 then -- A-Z
        byte = ((byte - 65 + 13) % 26) + 65
    elseif byte >= 97 and byte <= 122 then -- a-z
        byte = ((byte - 97 + 13) % 26) + 97
    end

    return string.char(byte)
end

-- Convert current line to ROT13
local function rot13_current_line()
    local line = vim.api.nvim_get_current_line()
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))

    local encoded = rot13(line)
    vim.api.nvim_set_current_line(encoded)

    -- Restore cursor position
    vim.api.nvim_win_set_cursor(0, {row, col})
end

-- Enable privacy mode
function M.enable(opts)
    opts = opts or {}
    local realtime = opts.realtime or M.realtime

    if M.enabled then
        vim.notify("Privacy mode already enabled", vim.log.levels.INFO)
        return
    end

    M.enabled = true
    M.realtime = realtime
    augroup = vim.api.nvim_create_augroup("PrivacyMode", { clear = true })

    if realtime then
        -- Real-time mode: text is encoded after word completion
        vim.notify("Privacy mode enabled - ROT13 encoding on word completion", vim.log.levels.INFO)

        local last_line_cache = ""
        local text_changed = false
        local insert_start_line = ""

        -- Track when we enter insert mode
        vim.api.nvim_create_autocmd("InsertEnter", {
            group = augroup,
            callback = function()
                text_changed = false
                insert_start_line = vim.api.nvim_get_current_line()
            end
        })

        -- Encode text after typing space, punctuation, or newline
        vim.api.nvim_create_autocmd({"TextChangedI"}, {
            group = augroup,
            callback = function()
                text_changed = true
                local pos = vim.api.nvim_win_get_cursor(0)
                local row, col = pos[1], pos[2]
                local line = vim.api.nvim_get_current_line()

                -- Check if we just typed a word-ending character
                if col > 0 then
                    local char_before = line:sub(col, col)

                    -- If space, punctuation, or other word boundary was typed
                    if char_before:match("[%s%p]") and line ~= last_line_cache then
                        -- Find the word before the cursor
                        local before_cursor = line:sub(1, col - 1)
                        local word_start = before_cursor:reverse():find("[%s%p]") or col
                        if word_start then
                            word_start = col - word_start
                        else
                            word_start = 0
                        end

                        -- Extract and encode the word
                        local word = line:sub(word_start + 1, col - 1)
                        if word:match("[a-zA-Z]") then
                            local encoded_word = rot13(word)
                            local new_line = line:sub(1, word_start) .. encoded_word .. line:sub(col)
                            vim.api.nvim_set_current_line(new_line)
                            -- Restore cursor position
                            vim.api.nvim_win_set_cursor(0, {row, col})
                        end

                        last_line_cache = vim.api.nvim_get_current_line()
                    else
                        last_line_cache = line
                    end
                end
            end
        })

        -- Only encode on leaving insert mode if text was actually changed
        vim.api.nvim_create_autocmd("InsertLeave", {
            group = augroup,
            callback = function()
                -- Only encode if text was changed during insert mode
                if not text_changed then
                    last_line_cache = ""
                    return
                end

                local pos = vim.api.nvim_win_get_cursor(0)
                local line = vim.api.nvim_get_current_line()
                local col = pos[2]

                -- Find the last word
                local before_cursor = line:sub(1, col + 1)
                local word_start = before_cursor:reverse():find("[%s%p]")
                if word_start then
                    word_start = col - word_start + 2
                else
                    word_start = 1
                end

                local word_end = col + 1
                local after_cursor = line:sub(word_end)
                local word_end_match = after_cursor:find("[%s%p]")
                if word_end_match then
                    word_end = word_end + word_end_match - 2
                else
                    word_end = #line
                end

                local word = line:sub(word_start, word_end)
                if word:match("[a-zA-Z]") then
                    local encoded_word = rot13(word)
                    local new_line = line:sub(1, word_start - 1) .. encoded_word .. line:sub(word_end + 1)
                    vim.api.nvim_set_current_line(new_line)
                    vim.api.nvim_win_set_cursor(0, pos)
                end

                last_line_cache = ""
                text_changed = false
            end
        })

    else
        -- Standard mode: encode on InsertLeave, decode on InsertEnter
        -- Convert text after leaving insert mode
        vim.api.nvim_create_autocmd("InsertLeave", {
            group = augroup,
            callback = function()
                -- Save cursor position
                local pos = vim.api.nvim_win_get_cursor(0)
                local line_count = vim.api.nvim_buf_line_count(0)

                -- Convert all lines to ROT13
                for i = 1, line_count do
                    local line = vim.api.nvim_buf_get_lines(0, i - 1, i, false)[1]
                    local encoded = rot13(line)
                    vim.api.nvim_buf_set_lines(0, i - 1, i, false, {encoded})
                end

                -- Restore cursor position
                vim.api.nvim_win_set_cursor(0, pos)
            end
        })

        -- Convert text before entering insert mode (so you can see what you're editing)
        vim.api.nvim_create_autocmd("InsertEnter", {
            group = augroup,
            callback = function()
                -- Save cursor position
                local pos = vim.api.nvim_win_get_cursor(0)
                local line_count = vim.api.nvim_buf_line_count(0)

                -- Convert all lines back from ROT13
                for i = 1, line_count do
                    local line = vim.api.nvim_buf_get_lines(0, i - 1, i, false)[1]
                    local decoded = rot13(line)
                    vim.api.nvim_buf_set_lines(0, i - 1, i, false, {decoded})
                end

                -- Restore cursor position
                vim.api.nvim_win_set_cursor(0, pos)
            end
        })

        vim.notify("Privacy mode enabled - text will be ROT13 encoded on InsertLeave", vim.log.levels.INFO)
    end
end

-- Disable privacy mode
function M.disable()
    if not M.enabled then
        vim.notify("Privacy mode already disabled", vim.log.levels.INFO)
        return
    end

    M.enabled = false

    if augroup then
        vim.api.nvim_del_augroup_by_id(augroup)
        augroup = nil
    end

    vim.notify("Privacy mode disabled - use :PrivacyModeDecodeBuffer to decode if needed", vim.log.levels.INFO)
    M.realtime = false
end

-- Toggle privacy mode
function M.toggle()
    if M.enabled then
        M.disable()
    else
        M.enable()
    end
end

-- Enable realtime mode
function M.enable_realtime()
    M.enable({ realtime = true })
end

-- Toggle realtime mode
function M.toggle_realtime()
    if M.enabled then
        M.disable()
    else
        M.enable({ realtime = true })
    end
end

-- Decode entire buffer (recover ROT13 text)
function M.decode_buffer()
    local pos = vim.api.nvim_win_get_cursor(0)
    local line_count = vim.api.nvim_buf_line_count(0)

    for i = 1, line_count do
        local line = vim.api.nvim_buf_get_lines(0, i - 1, i, false)[1]
        local decoded = rot13(line)
        vim.api.nvim_buf_set_lines(0, i - 1, i, false, {decoded})
    end

    vim.api.nvim_win_set_cursor(0, pos)
    vim.notify("Buffer decoded (ROT13 reversed)", vim.log.levels.INFO)
end

-- Decode current line
function M.decode_line()
    local pos = vim.api.nvim_win_get_cursor(0)
    local line = vim.api.nvim_get_current_line()
    local decoded = rot13(line)
    vim.api.nvim_set_current_line(decoded)
    vim.api.nvim_win_set_cursor(0, pos)
    vim.notify("Line decoded (ROT13 reversed)", vim.log.levels.INFO)
end

-- Decode visual selection
function M.decode_selection()
    local start_pos = vim.fn.getpos("'<")
    local end_pos = vim.fn.getpos("'>")
    local start_line = start_pos[2]
    local end_line = end_pos[2]
    local start_col = start_pos[3] - 1
    local end_col = end_pos[3]

    if start_line == end_line then
        -- Single line selection
        local line = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)[1]
        local selected = line:sub(start_col + 1, end_col)
        local decoded = rot13(selected)
        local new_line = line:sub(1, start_col) .. decoded .. line:sub(end_col + 1)
        vim.api.nvim_buf_set_lines(0, start_line - 1, start_line, false, {new_line})
    else
        -- Multi-line selection
        for i = start_line, end_line do
            local line = vim.api.nvim_buf_get_lines(0, i - 1, i, false)[1]
            local decoded = rot13(line)
            vim.api.nvim_buf_set_lines(0, i - 1, i, false, {decoded})
        end
    end

    vim.notify("Selection decoded (ROT13 reversed)", vim.log.levels.INFO)
end

-- Setup function
function M.setup()
    -- Create commands
    vim.api.nvim_create_user_command("PrivacyModeEnable", M.enable, {})
    vim.api.nvim_create_user_command("PrivacyModeDisable", M.disable, {})
    vim.api.nvim_create_user_command("PrivacyModeToggle", M.toggle, {})

    -- Real-time mode commands
    vim.api.nvim_create_user_command("PrivacyModeEnableRealtime", M.enable_realtime, {})
    vim.api.nvim_create_user_command("PrivacyModeToggleRealtime", M.toggle_realtime, {})

    -- Decode commands (to recover ROT13 text)
    vim.api.nvim_create_user_command("PrivacyModeDecodeBuffer", M.decode_buffer, {})
    vim.api.nvim_create_user_command("PrivacyModeDecodeLine", M.decode_line, {})
    vim.api.nvim_create_user_command("PrivacyModeDecodeSelection", M.decode_selection, { range = true })

    -- Keymaps
    vim.keymap.set("n", "<leader>pp", M.toggle, { desc = "Toggle Privacy Mode (ROT13)" })
    vim.keymap.set("n", "<leader>pr", M.toggle_realtime, { desc = "Toggle Privacy Mode - Realtime (ROT13)" })

    -- Decode keymaps
    vim.keymap.set("n", "<leader>pd", M.decode_buffer, { desc = "Decode entire buffer (recover ROT13)" })
    vim.keymap.set("n", "<leader>pl", M.decode_line, { desc = "Decode current line (recover ROT13)" })
    vim.keymap.set("v", "<leader>pd", M.decode_selection, { desc = "Decode selection (recover ROT13)" })
end

return M
