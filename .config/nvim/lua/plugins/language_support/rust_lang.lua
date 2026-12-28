local extension_path = vim.env.HOME .. '/.local/share/nvim/mason/packages/codelldb/extension/'
local codelldb_path = extension_path .. 'adapter/codelldb'
local liblldb_path = extension_path .. 'lldb/lib/liblldb.so'

-- Rust specific
vim.g.rustaceanvim = {
  dap = {
    adapter = require('rustaceanvim.config').get_codelldb_adapter(codelldb_path, liblldb_path),
  },

  server = {
    on_attach = function(client, bufnr)
    end,
    default_settings = {
      ['rust-analyzer'] = {
        cargo = {
          allFeatures = false,
          targetDir = true,
          buildScripts = { enable = true }
        },

        checkOnSave = {
          allTargets = true,
          command = "check",
        },

        procMacro = {
          enable = false,
        },
      },
    },
  },
}
