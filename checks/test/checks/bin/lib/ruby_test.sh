#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../harness/suite.sh"
load guards

test_ruby_comments() {
  say "guards read Ruby comments with Ruby's own parser"
  local repo
  forms_repo
  cat >"$repo/label.rb" <<'EOF'
# encoding: utf-8
validates :color, format: { with: /\A#[0-9a-f]+\z/ }
x = { a => /#/, hash: /"#/ }
y = ok ? /#/ : /b#/
z = "##{x}"
w = %w[# x] + [%q(#), %r{\A#!/}]
t = <<~TXT
  # not one
TXT
name.match?(/#/)
# a real comment
v = { with: /\A[^"]+\z/ }
u = 1 # another
=begin
a block
=end
# frozen_string_literal: true
__END__
# Heading
EOF
  printf '%s\n' '# note: keep this' '# -*- a real comment -*-' '# -*- encoding: utf-8 -*-' \
    'X = 1' >"$repo/magic.rb"
  printf '%s\n' '#!/usr/bin/env ruby' '# -*- encoding: utf-8 -*-' 'puts 1' >"$repo/tool"
  printf '# a comment\n' >"$repo/only.rb"
  run_log "$repo/checks/bin/guards"
  assert_found label.rb "$COMMENT_FOUND" "11 13 14 15 16 17"
  assert_found magic.rb "$COMMENT_FOUND" "1 2"
  assert_found only.rb "$COMMENT_FOUND" "1"
  assert_found tool "$COMMENT_FOUND" ""
}

test_ruby_skips() {
  say "guards find a Ruby skip anywhere on a line and pass a name that only looks like one"
  local repo
  forms_repo
  mkdir -p "$repo/test/models" "$repo/spec" "$repo/app"
  cat >"$repo/test/models/order_test.rb" <<'EOF'
class OrderTest
  STATES = %w[
    paid
    pending
  ].freeze
  setup { skip "one" }
  test("later") { skip }
  test "x" do
    pending = 3
    context = create(:order, pending: true)
    assert_equal pending, post.skip
    records.skip(2)
    return skip "a" if pending
    ready and skip
    skip_until 2099, 1, 1, "later"
  end
end
EOF
  printf '%s\n' 'class ActiveSupport::TestCase' '  setup do' '    skip "all"' '  end' 'end' >"$repo/test/test_helper.rb"
  printf '%s\n' 'class Order' '  def self.late' '    pending.where(late: true)' '  end' 'end' >"$repo/app/order.rb"
  cat >"$repo/spec/order_spec.rb" <<'EOF'
RSpec.describe "tagged", :skip do
  it "has no body"
  it "shared", &BODY
  it { rows.map { it + 1 } }
  describe "z", focus: false, skip: nil do
    it "q", :focus do
    end
    it "r", skip: "later" do
    end
    it "s", :aggregate_failures, pending: true do
    end
  end
  allow(user).to receive(:skip)
  example "application/json", :body, { a: 1 }
  before { xit "x" }
  HANDLER.(1)
  it "t", :skip => "later" do
  end
end
EOF
  run_log "$repo/checks/bin/guards"
  assert_found test/models/order_test.rb "$SKIP_FOUND" "6 7 13 14 15"
  assert_found test/test_helper.rb "$SKIP_FOUND" "3"
  assert_found spec/order_spec.rb "$SKIP_FOUND" "1 2 6 8 10 15 17"
  assert_found app/order.rb "$SKIP_FOUND" ""
}

run_tests test_ruby_comments test_ruby_skips
