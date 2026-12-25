# Standard developer interface for validating this repository. Installation and
# bootstrap of the dotfiles stay independent of just. Run `just` to list recipes.

default:
    @just --list

# README, shell syntax (zsh -n, bash -n, sh -n), ShellCheck and config parsing; executes nothing from the repo
check:
    bash scripts/check.sh

# Reproduce the applicable CI checks locally (needs zsh and shellcheck for files of those kinds)
ci-checks: check
