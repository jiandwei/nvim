-- Core options and native packages must be initialized first.
local core = require 'config.core'
require 'config.ui'
local development = require 'config.development'
require 'config.execution'
development.setup_editing()
require 'config.writing'
core.setup_reload()
