# Modules
import '10-base.just'
import? '20-home.just'

# Default

default:
  @just --justfile /usr/share/forever-egg-soup/just/00-main.just --list
