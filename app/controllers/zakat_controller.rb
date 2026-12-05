class ZakatController < ApplicationController
  def show
    @profile = Current.user.zakat_profile
    @breadcrumbs = [ [ t("breadcrumbs.home"), root_path ], [ t("zakat.show.title"), nil ] ]

    if @profile.nil?
      render :onboarding
    else
      @report = Zakat::Calculator.new(Current.user).report
    end
  end
end
