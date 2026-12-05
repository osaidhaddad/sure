# Which accounts a user reports zakat on.
#
# Zakat falls on the owner, so a user's report covers the accounts they own
# (accounts.owner_id). An account loses its owner when that user is deleted
# (the foreign key nullifies it); such an account is reported by the family's
# default owner, the same user Account#assign_default_owner would pick, so its
# wealth is not silently left out of every report.
module Zakat::Ownership
  def self.accounts_for(user, scope: :visible)
    accounts = user.family.accounts.public_send(scope)
    owners = default_owner?(user) ? [ user.id, nil ] : [ user.id ]
    accounts.where(owner_id: owners)
  end

  def self.default_owner?(user)
    users = user.family.users
    default = users.where(role: "admin").order(:created_at, :id).first ||
      users.where(role: "super_admin").order(:created_at, :id).first ||
      users.order(:created_at, :id).first
    default&.id == user.id
  end
end
