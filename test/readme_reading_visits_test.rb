require "test_helper"

class ReadmeReadingVisitsTest < ActiveSupport::TestCase
  test "the README describes how to read one visit's value with an example" do
    readme = File.read(File.expand_path("../README.md", __dir__))
    code_blocks = readme.scan(/```ruby\n(.*?)```/m).flatten

    assert code_blocks.any? { |code| code.include?("run.value_at(") }, "expected a Ruby example calling run.value_at(key)"
    assert_match(/`run\.value_at\(/, readme.gsub(/```ruby\n.*?```/m, ""), "expected the prose to describe run.value_at")
  end
end
