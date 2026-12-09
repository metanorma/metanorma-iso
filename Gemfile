source "https://rubygems.org"

gemspec

gem "canon"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
gem "html2doc", "~> 1.12.0"
gem "isodoc", "~> 3.7.46"
# 0.8.213 dropped the element_order of plan-hydrated content-bearing
# models and 0.8.213+ crashed on metanorma-iso STS documents
# (lutaml-model#1369, metanorma/lutaml-model#1373, #1388); fixed in
# 0.8.218.
gem "lutaml-model", "0.8.218"

gem "metanorma-document", "~> 0.5.21"
gem "metanorma-mirror", "~> 1.0"
gem "metanorma-plugin-lutaml", "~> 0.7"
gem "metanorma-standoc", "~> 3.5.42"
gem "metanorma-utils", "~> 2.0"
gem "omml", "~> 0.2.11"
gem "openssl"
gem "rake", "~> 13.0"
gem "relaton", "~> 3.1.24"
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
