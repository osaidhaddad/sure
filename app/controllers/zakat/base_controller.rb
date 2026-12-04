# Shared scoping for the zakat screens. Everything reads and writes through
# Current.user: a profile, its account settings and its payments are never
# reachable by another member of the family.
class Zakat::BaseController < ApplicationController
  private
    def require_profile!
      @profile = Current.user.zakat_profile
      redirect_to zakat_path, alert: t("zakat.flash.setup_first") if @profile.nil?
    end

    # The accounts a user reports zakat on: the ones they own. Writing a
    # setting is limited to the same set; an owner always passes
    # Account.writable_by, so no shared account can be reclassified by a
    # member it was only shared with.
    def owned_accounts
      Current.family.accounts.visible.where(owner_id: Current.user.id)
        .includes(:accountable, :zakat_account_setting)
        .order(:name)
    end
end
