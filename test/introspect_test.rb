require "test_helper"

class IntrospectTest < Minitest::Spec
  let(:my_activity) do
    Class.new(Trailblazer::Activity::Railway) do
    end
  end

  it "allows Circuit::Node::Introspect-ation" do
    node = Trailblazer::Circuit::Node::Introspect.find_path(my_activity, [:"End.success"])
    assert_equal node.task.nodes[:"task_wrap.call_task"].task, my_activity.to_h[:outputs][:success].signal

    node = Trailblazer::Circuit::Node::Introspect.find_path(my_activity, [:"End.success", :"task_wrap.call_task"])
    assert_equal node.task, my_activity.to_h[:outputs][:success].signal
  end

  it "works with nested topologies" do
    my_activity = self.my_activity

    my_parent_activity = Class.new(Trailblazer::Activity::Railway) do
      step :a
      step Subprocess(my_activity), id: :b
    end

    node = Trailblazer::Circuit::Node::Introspect.find_path(my_parent_activity, [:b, :"task_wrap.call_task", :"End.success", :"task_wrap.call_task"])
    assert_equal node.task, my_activity.to_h[:outputs][:success].signal
  end
end
