-- Make gitsigns diff .ipynb buffers against the jupytext-rendered version of
-- the base, rather than the raw notebook JSON that git stores.
--
-- Relies on gitsigns internals (Obj:get_show_text), so it may break when
-- gitsigns is updated. If it does, gitsigns just falls back to diffing JSON.
local M = {}

local function convert(lines, format)
	local async = require('gitsigns.async')
	local cmd = { 'jupytext', '--from', 'ipynb', '--to', format, '--output', '-' }
	local proc = async.await(
		3,
		vim.system,
		cmd,
		{ text = true, stdin = table.concat(lines, '\n') .. '\n' }
	)
	if proc.code ~= 0 then
		return nil
	end
	-- Keep the trailing newline: it becomes the final '' element, which is how
	-- gitsigns represents a buffer with 'endofline' set
	return vim.split(proc.stdout, '\n', { plain = true })
end

function M.setup()
	local okObj, git = pcall(require, 'gitsigns.git')
	local okJt, jupytext = pcall(require, 'jupytext')
	if not (okObj and okJt and git.Obj and git.Obj.get_show_text) then
		return
	end
	local Obj = git.Obj
	if Obj._jupytext_wrapped then
		return
	end
	Obj._jupytext_wrapped = true

	local orig = Obj.get_show_text
	Obj.get_show_text = function(self, revision, relpath)
		local stdout, stderr = orig(self, revision, relpath)
		local path = relpath or self.relpath or ''
		-- Buffer-local format overrides aren't readable here (async context)
		local format = jupytext.opts.format
		if
			not path:match('%.ipynb$')
			or type(format) ~= 'string'
			or format == 'ipynb'
			or stderr
			or #stdout == 0
			or (#stdout == 1 and stdout[1] == '')
		then
			return stdout, stderr
		end
		return convert(stdout, format) or stdout, stderr
	end
end

return M
