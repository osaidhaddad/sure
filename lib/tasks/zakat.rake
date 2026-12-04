namespace :zakat do
  desc "Load the zakat demo accounts for a user: bin/rails \"zakat:demo[user@example.com]\""
  task :demo, [ :email ] => :environment do |_task, args|
    email = args[:email].presence || abort("Usage: bin/rails \"zakat:demo[user@example.com]\"")
    user = User.find_by(email: email) || abort("No user with email #{email}")

    accounts = Zakat::DemoScenario.new(user).load!
    puts "Loaded #{accounts.size} demo accounts and metal prices for #{email}. Open /zakat to see the report."
  end

  desc "Create the demo login (user@example.com / Password1!) if missing and load the zakat demo for it"
  task demo_setup: :environment do
    email = Rails.application.config_for(:demo).fetch(:email)
    Demo::Generator.new.generate_empty_data!(skip_clear: true) unless User.exists?(email: email)

    accounts = Zakat::DemoScenario.new(User.find_by!(email: email)).load!
    puts "Loaded #{accounts.size} demo accounts. Sign in as #{email} and open /zakat."
  end

  desc "Remove the zakat demo accounts for a user"
  task :clear_demo, [ :email ] => :environment do |_task, args|
    user = User.find_by(email: args[:email].to_s) || abort("No user with email #{args[:email]}")
    Zakat::DemoScenario.new(user).clear!
    puts "Removed the zakat demo accounts for #{user.email}."
  end
end
