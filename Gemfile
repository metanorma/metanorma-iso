source "https://rubygems.org"

gemspec

gem "canon"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
gem "kaleidl", "~> 0.1"
# Temporary, for the stacked build on metanorma/metanorma#2104.
gem "metanorma", github: "metanorma/metanorma", branch: "ra/metanorma-taste-299-x2"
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
