source "https://rubygems.org"

gemspec

# The mxg stack: the metanorma gems this branch works with are carried as
# one PR per repository, cross-linked — the set is listed in
# metanorma/mxg (MXG-STACK.md). Nothing is released for it.
gem "metanorma", github: "metanorma/metanorma", branch: "feat/mxg-stack"

gem "canon"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
gem "kaleidl", "~> 0.1"
gem "leptris", "!= 1.9.466.0"
gem "metanorma-plugin-lutaml", "~> 0.7"
gem "openssl"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.6"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "sassc-embedded", "~> 1"
gem "simplecov", "~> 0.15"
gem "timecop", "~> 0.9"
gem "webmock"

eval_gemfile("Gemfile.devel") rescue nil
