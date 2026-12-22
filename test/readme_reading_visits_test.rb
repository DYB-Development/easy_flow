require "test_helper"

class ReadmeReadingVisitsTest < ActiveSupport::TestCase
  test "the README describes how to read one visit's value with an example" do
    readme = File.read(File.expand_path("../README.md", __dir__))
    code_blocks = readme.scan(/```ruby\n(.*?)```/m).flatten

    assert code_blocks.any? { |code| code.include?("run.value_at(") }, "expected a Ruby example calling run.value_at(key)"
    assert_match(/`run\.value_at\(/, readme.gsub(/```ruby\n.*?```/m, ""), "expected the prose to describe run.value_at")
  end

  test "the README describes how to read a step's latest visit with an example" do
    readme = File.read(File.expand_path("../README.md", __dir__))
    code_blocks = readme.scan(/```ruby\n(.*?)```/m).flatten

    assert code_blocks.any? { |code| code.include?("run.latest_visit(") }, "expected a Ruby example calling run.latest_visit(step_id)"
    assert_match(/`run\.latest_visit\(/, readme.gsub(/```ruby\n.*?```/m, ""), "expected the prose to describe run.latest_visit")
  end

  test "the README describes how to read the last recorded visit with an example" do
    readme = File.read(File.expand_path("../README.md", __dir__))
    code_blocks = readme.scan(/```ruby\n(.*?)```/m).flatten

    assert code_blocks.any? { |code| code.include?("run.last_visit") }, "expected a Ruby example calling run.last_visit"
    assert_match(/`run\.last_visit/, readme.gsub(/```ruby\n.*?```/m, ""), "expected the prose to describe run.last_visit")
  end

  test "the README describes how to read a run's visit keys with an example" do
    readme = File.read(File.expand_path("../README.md", __dir__))
    code_blocks = readme.scan(/```ruby\n(.*?)```/m).flatten

    assert code_blocks.any? { |code| code.include?("run.visit_keys") }, "expected a Ruby example calling run.visit_keys"
    assert_match(/`run\.visit_keys/, readme.gsub(/```ruby\n.*?```/m, ""), "expected the prose to describe run.visit_keys")
  end
end
