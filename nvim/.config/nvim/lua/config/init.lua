--
-- Config Entrypoint
--

local util = require("util")

-- We will need to collect LSP capabilities as we setup plugins
local lsp_caps = vim.lsp.protocol.make_client_capabilities()

-- Make a group for all our custom autocmd
local augroup = vim.api.nvim_create_augroup("usercmd", { clear = true })

--
-- Rice our ride first
--

local ricing = require("config.ricing")

--
-- QOL stuff
--

local snacks = require("snacks")
snacks.setup({
   bigfile = {
      enabled = true,
      size = 2 * 1024 * 1024, -- 2MiB
      line_length = 1000,
      notify = true,
   },
   dashboard = {
      enabled = true,
      sections = {
         { section = "header" },
         {
            icon = " ",
            title = "Recent Files",
            section = "recent_files",
            limit = 10,
            cwd = true,
            filter = function(file)
               return string.match(file, "/%.git/") == nil
            end,
            indent = 2,
            padding = 1,
         },
      },
   },
   explorer = { enabled = true },
   image = {
      enabled = true,
      force = vim.env["TERM"] == "wezterm",
   },
   indent = {
      enabled = true,
      indent = {
         enabled = true,
         char = "┆",
      },
      scope = {
         enabled = true,
         char = "┆",
         hl = "SnacksIndent2",
      },
   },
   input = {
      enabled = true,
      icon_pos = "title",
   },
   picker = {
      enabled = true,
      layout = function(source)
         return {
            cycle = true,
            preset = util.ternary(
               source ~= nil and (
                  string.match(source, "[Ff]ile")
                  or string.match(source, "[Gg]rep")
                  or string.match(source, "[Ll]sp")
               ),
               vim.o.columns >= 120 and "default" or "vertical",
               "select"
            ),
         }
      end,
      matcher = {
         sort_empty = true,
         cwd_bonus = true,
         frecency = true,
         history_bonus = true,
      },
      ui_select = true,
   },
   rename = { enabled = true },
   scope = { enabled = true },
   styles = {
      input = {
         title_pos = "left",
         relative = "cursor",
         width = 40,
         row = -3,
         col = -1,
      },
   },
})

-- Use ctrl-w to close tabs
util.noremap("n", "<C-w>", util.thunk(snacks.bufdelete.delete))

-- Toggle terminal on ctrl-\
util.noremap({ "n", "t" }, [[<C-\>]], function()
   snacks.terminal.toggle(nil, {
      win = {
         height = 0.25,
         wo = {
            winbar = "",
         },
      },
   })
end)

-- Highlight yanked text
vim.api.nvim_create_autocmd("TextYankPost", {
   group = augroup,
   callback = function()
      vim.highlight.on_yank({
         timeout = 500,
         on_visual = false,
      })
   end,
})

if vim.fn.has("nvim-0.12") == 0 then
   -- Use TreeSitter for better highlight
   require("nvim-treesitter.configs").setup({ ---@diagnostic disable-line: missing-fields
      auto_install = true,
      ensure_installed = {
         "json",
         "lua",
         "markdown",
         "markdown_inline",
         "regex",
         "toml",
         "yaml",
      },
      highlight = {
         enable = true,
      },
      incremental_selection = {
         enable = true,
      },
      textobjects = {
         enable = true,
      },
   })
end

--
-- Navigation
--

util.noremap("n", "<leader>t", util.thunk(snacks.explorer.open))

local fff = require("fff")
fff.setup({})

vim.api.nvim_create_user_command(
   "FFFDownload",
   function() require("fff.download").download_or_build_binary() end,
   { desc = "Download or build the FFF binary", }
)

util.noremap("n", "<leader><Tab>", util.thunk(fff.find_files))
util.noremap("n", "<leader><S-Tab>", util.thunk(fff.live_grep))

util.noremap("n", "gc", function()
   fff.live_grep({ query = vim.fn.expand("<cword>") })
end)

--
-- Completion
--

-- Setup blink for completion
local blink = require("blink.cmp")
blink.setup({
   keymap = {
      preset = "enter",
   },
   completion = {
      keyword = {
         range = "prefix",
      },
      documentation = {
         auto_show = true,
      },
   },
   fuzzy = {
      implementation = "prefer_rust_with_warning",
   },
   sources = {
      default = {
         "lsp",
         "calc",
         "path",
         "buffer",
      },
      providers = {
         calc = {
            name = "calc",
            module = "blink-calc",
            opts = {
               show_equation = true,
               show_bases = true,
               group_digits = "_",
            },
         },
      },
   },
   signature = {},
   snippets = {},
   appearance = {
      nerd_font_variant = "mono",
   },
   cmdline = {
      enabled = false,
   },
   term = {
      enabled = false,
   },
})

lsp_caps = util.update_caps(lsp_caps, blink.get_lsp_capabilities())

--
-- Diagnostics
--

-- Only show virtual text for warnings and above
vim.diagnostic.config({
   underline = true,
   virtual_text = {
      severity = {
         min = vim.diagnostic.severity.WARN,
      },
   },
})

-- Diagnostics navigation
util.noremap("n", "g[", function()
   vim.diagnostic.jump({ count = -1 })
end)
util.noremap("n", "g]", function()
   vim.diagnostic.jump({ count = 1 })
end)

-- Show diagnostic at cursor position in a floating window
vim.api.nvim_create_autocmd("CursorHold", {
   group = augroup,
   callback = function()
      vim.diagnostic.open_float(nil, {
         focusable = false,
         close_events = {
            "BufLeave",
            "CursorMoved",
            "InsertEnter",
         },
         scope = "cursor",
         source = "if_many",
      })
   end,
})

--
-- LSP
--

-- Code actions indicator
local lightbulb = require("nvim-lightbulb")
lightbulb.setup({ ---@diagnostic disable-line: missing-fields
   sign = {
      text = ricing.lightbulb_icon,
   },
})

---Setup LSP in buffer
---@param client vim.lsp.Client
---@param bufnr integer?
local function lsp_on_attach(client, bufnr)
   local caps = client.server_capabilities or vim.empty_dict()

   ---Set up keymap if the server supports the required capability
   ---@param cap string
   ---@param key string
   ---@param action function
   ---@return boolean
   local function lsp_noremap(cap, key, action)
      if caps[cap] then
         util.noremap("n", key, util.thunk(action), bufnr)
         return true
      end
      return false
   end

   -- Show symbol documentation
   lsp_noremap("hoverProvider", "<leader>d", vim.lsp.buf.hover)

   -- Show signature help
   lsp_noremap("signatureHelpProvider", "<C-s>", vim.lsp.buf.signature_help)

   -- Code navigation
   lsp_noremap("definitionProvider", "gd", snacks.picker.lsp_definitions)
   lsp_noremap("declarationProvider", "gD", snacks.picker.lsp_declarations)
   lsp_noremap("referencesProvider", "gr", snacks.picker.lsp_references)
   lsp_noremap("implementationProvider", "gi", snacks.picker.lsp_implementations)
   lsp_noremap("typeDefinitionProvider", "gy", snacks.picker.lsp_type_definitions)
   lsp_noremap("documentSymbolProvider", "gs", snacks.picker.lsp_symbols)
   lsp_noremap("workspaceSymbolProvider", "<leader>s", snacks.picker.lsp_workspace_symbols)

   -- Rename symbol
   lsp_noremap("renameProvider", "<leader>r", vim.lsp.buf.rename)

   -- Format
   lsp_noremap("documentFormattingProvider", "<leader>f", vim.lsp.buf.format)
   if caps["documentRangeFormattingProvide"] then
      util.noremap("v", "<leader>f", util.thunk(vim.lsp.buf.format), bufnr)
   end

   -- Code actions
   if lsp_noremap("codeActionProvider", "<leader>a", vim.lsp.buf.code_action) then
      vim.api.nvim_create_autocmd({ "BufEnter", "InsertLeave", "CursorHold" }, {
         group = augroup,
         buffer = bufnr,
         callback = util.thunk(lightbulb.update_lightbulb),
      })
   end

   -- Code lens
   if lsp_noremap("codeLensProvider", "<leader>l", vim.lsp.codelens.run) then
      if vim.fn.has("nvim-0.12") == 1 then
         vim.lsp.codelens.enable(true, { bufnr = bufnr })
      else
         vim.api.nvim_create_autocmd({ "BufEnter", "InsertLeave" }, {
            group = augroup,
            buffer = bufnr,
            callback = function()
               ---@diagnostic disable-next-line: deprecated
               vim.lsp.codelens.refresh({ bufnr = bufnr })
            end,
         })
      end
   end

   if caps.inlayHintProvider then
      vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
   end
end

-- Mason package manager for LSP servers and linters
require("mason").setup()

local mason_lspconfig = require("mason-lspconfig")
mason_lspconfig.setup({
   ensure_installed = {
      "jsonls",
      "lua_ls",
      "taplo",
      "yamlls",
   },
   automatic_install = true,
   -- This key does not exist on mason-lspconfig < 2.x so will be ignored
   automatic_enable = {
      exclude = {
         -- Handled by Rustaceanvim
         "rust-analyzer",
      },
   },
})

if vim.fn.has("nvim-0.11.3") == 1 then
   vim.api.nvim_create_autocmd("LspAttach", {
      group = augroup,
      callback = function(args)
         local client = vim.lsp.get_client_by_id(args.data.client_id)
         if client ~= nil then
            return lsp_on_attach(client, args.buf)
         end
      end,
   })

   vim.lsp.config("*", {
      capabilities = lsp_caps,
   })

   util.when(vim.env["COPILOT_GH_HOST"], function(gh_host)
      vim.lsp.config("copilot", {
         settings = {
            ["github-enterprise"] = {
               uri = gh_host,
            },
         },
      })
   end)

   vim.lsp.config("jsonls", {
      settings = {
         json = {
            validate = true,
         },
      },
      before_init = function(_params, config)
         ---@diagnostic disable-next-line: inject-field
         config.settings.json.schemas = require("schemastore").json.schemas()
      end,
   })

   vim.lsp.config("yamlls", {
      settings = {
         yaml = {
            format = {
               enable = true,
            },
            validate = true,
            completion = true,
            schemaStore = {
               enable = false
            },
         },
      },
      before_init = function(_params, config)
         ---@diagnostic disable-next-line: inject-field
         config.settings.yaml.schemas = require("schemastore").yaml.schemas()
      end,
   })

   vim.lsp.config("fsautocomplete", {
      cmd = {
         "fsautocomplete",
         "--adaptive-lsp-server-enabled",
         "--project-graph-enabled",
         "--use-fcs-transparent-compiler",
      },
      cmd_env = {
         DOTNET_ROLL_FORWARD = "LatestMajor",
      },
      before_init = function(_params, config)
         config.settings = {
            FSharp = vim.tbl_deep_extend("force", {},
               config.settings.FSharp,
               vim.fn["fsharp#getServerConfig"]()
            ),
         }
      end,
      on_init = function(client, _init_result)
         -- Workaround a weird freeze issue with FSAC
         -- See: https://github.com/neovim/neovim/issues/36257
         client.server_capabilities.semanticTokensProvider = nil

         vim.api.nvim_create_user_command(
            "FSharpLoadProject",
            function(opts)
               ---@diagnostic disable-next-line: param-type-mismatch
               client:notify("fsharp/workspaceLoad", {
                  TextDocuments = util.imap(
                     opts.fargs,
                     function(arg)
                        return { Uri = vim.uri.from_fname(vim.fs.abspath(arg)) }
                     end
                  ),
               })
            end,
            { nargs = "+", complete = "file" }
         )
      end,
   })
else
   local lspconfig = require("lspconfig")

   mason_lspconfig.setup_handlers({
      function(server_name)
         lspconfig[server_name].setup({
            capabilities = lsp_caps,
            on_attach = lsp_on_attach,
         })
      end,
      ["jsonls"] = function()
         lspconfig.jsonls.setup({
            capabilities = lsp_caps,
            on_attach = lsp_on_attach,
            settings = {
               json = {
                  schemas = require("schemastore").json.schemas(),
                  validate = {
                     enable = true,
                  },
               },
            },
         })
      end,
      ["yamlls"] = function()
         lspconfig.yamlls.setup(require("yaml-companion").setup({
            lspconfig = {
               capabilities = lsp_caps,
               on_attach = lsp_on_attach,
               settings = {
                  yaml = {
                     schemaStore = {
                        enable = false,
                        url = "",
                     },
                     schemas = require("schemastore").yaml.schemas(),
                     trace = {
                        server = "info",
                     },
                  },
               },
            },
         }))
      end,
      ["omnisharp"] = function()
         lspconfig.omnisharp.setup({
            capabilities = lsp_caps,
            on_attach = function(client, bufnr)
               -- For some reason OmniSharp mis-represents its capabilities, so patch it here
               client.server_capabilities = util.update_caps(client.server_capabilities, {
                  codeActionProvider = vim.empty_dict(),
                  definitionProvider = true,
                  documentFormattingProvider = true,
                  documentRangeFormattingProvider = true,
                  hoverProvider = true,
                  renameProvider = vim.empty_dict(),
               })

               return lsp_on_attach(client, bufnr)
            end,
            settings = {
               formattingOptions = {
                  enableEditorConfigSupport = true,
                  organizeImports = true,
               },
               msbuild = {
                  loadProjectsOnDemand = false,
               },
               roslynExtensionsOptions = {
                  enableAnalyzerSupport = true,
                  enableDecompilationSupport = true,
                  enableImportCompletion = true,
               },
            },
         })
      end,
      ["luau_lsp"] = function()
         require("luau-lsp").setup({ ---@diagnostic disable-line: missing-fields
            platform = {
               type = "standard",
            },
            sourcemap = {
               enabled = false,
            },
            types = {
               roblox_security_level = "None",
            },
            fflags = {
               enable_new_solver = true,
            },
            server = {
               capabilities = lsp_caps,
               on_attach = lsp_on_attach,
            },
         })
      end,
   })
end

require("crates").setup({
   lsp = {
      enabled = true,
      actions = true,
      completion = true,
      hover = true,
   },
})

-- Rustaceanvim uses this weird global config thing
vim.g.rustaceanvim = { ---@type rustaceanvim.Config
   tools = {
      rustc = {
         default_edition = "2024",
      },
   },
   server = {
      capabilities = util.update_caps(
         lsp_caps,
         require("rustaceanvim.config.server").create_client_capabilities()
      ),
      standalone = false,
      default_settings = {
         ["rust-analyzer"] = {
            assist = {
               emitMustUse = true,
               preferSelf = true,
            },
            cargo = {
               allTargets = false,
            },
            completion = {
               fullFunctionSignatures = {
                  enable = true,
               },
            },
            inlayHints = {
               closureCaptureHints = {
                  enable = true,
               },
               implicitDrops = {
                  enable = true,
               },
               lifetimeElisionHints = {
                  enable = "skip_trivial",
               },
               parameterHints = {
                  enable = false,
               },
               typeHints = {
                  enable = false,
               },
            },
            lens = {
               enable = false,
            },
         },
      },
   },
   dap = {
      autoload_configurations = false,
   },
}

vim.api.nvim_create_autocmd("FileType", {
   group = vim.api.nvim_create_augroup("nvim-metals", {
      clear = true,
   }),
   pattern = {
      "sbt",
      "scala",
   },
   callback = function()
      require("metals").initialize_or_attach({
         capabilities = lsp_caps,
         on_attach = lsp_on_attach,
         init_options = {
            compilerOptions = vim.empty_dict(),
            statusBarProvider = "on",
         },
         settings = {
            javaHome = "/usr/lib/jvm/java-21-openjdk",
            showImplicitArguments = true,
         },
         tvp = vim.empty_dict(),
      })
   end,
})

require("nvim-dap-virtual-text").setup({ ---@diagnostic disable-line: missing-fields
   enabled = true,
})

--
-- Clanker
--

local codecompanion = require("codecompanion")
codecompanion.setup({
   adapters = {
      http = {
         ["local"] = function()
            return require("codecompanion.adapters").extend("openai_compatible", {
               env = {
                  url = "http://localhost:12434",
                  api_key = "sk-local",
               },
            })
         end,
      },
   },
   interactions = {
      chat = {
         adapter = "kilocode",
      },
      inline = {
         adapter = "kilocode",
      },
   },
   display = {
      action_palette = {
         provider = "snacks",
      },
   },
})

util.noremap({ "n", "v" }, "<leader><S-a>", util.thunk(codecompanion.actions))

local cursortab = require("cursortab")
cursortab.setup({
   keymaps = {
      accept = false,
      partial_accept = false,
   },
   behavior = {
      enabled_modes = { "insert" },
   },
   provider = {
      type = "sweep",
      url = "http://localhost:12434",
      model = "fim",
   },
})

util.noremap("i", "<Tab>",
   function()
      return cursortab.partial_accept() and "" or "<Tab>"
   end,
   { expr = true }
)
util.noremap("i", "<S-Tab>",
   function()
      return cursortab.accept() and "" or "<S-Tab>"
   end,
   { expr = true }
)
