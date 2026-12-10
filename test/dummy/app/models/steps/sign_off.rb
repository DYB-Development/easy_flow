module Steps
  class SignOff
    include EasyFlow::Step

    step_name "Sign off"

    setting :demo, steps_of: :question
  end
end
