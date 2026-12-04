# Gold and silver prices per gram, which turn the nisab weights into money.
# Prices belong to the family (they are market data, not anyone's private
# figures) and are stored in the report currency of the user entering them.
class Zakat::MetalPricesController < Zakat::BaseController
  before_action :require_profile!

  def create
    price = Current.family.zakat_metal_prices.find_or_initialize_by(
      metal: price_params[:metal], currency: @profile.currency, date: price_params[:date].presence || Date.current
    )
    price.assign_attributes(price_per_gram: price_params[:price_per_gram], source: "manual")

    if price.save
      redirect_back_or_to edit_zakat_profile_path, notice: t("zakat.flash.price_saved")
    else
      redirect_back_or_to edit_zakat_profile_path, alert: price.errors.full_messages.to_sentence
    end
  end

  def fetch
    fetched = ZakatMetalPrice::METALS.filter_map do |metal|
      ZakatMetalPrice.fetch_from_provider(family: Current.family, metal: metal, currency: @profile.currency)
    end

    if fetched.size == ZakatMetalPrice::METALS.size
      redirect_back_or_to edit_zakat_profile_path, notice: t("zakat.flash.prices_fetched")
    else
      redirect_back_or_to edit_zakat_profile_path, alert: t("zakat.flash.prices_unavailable")
    end
  end

  def destroy
    Current.family.zakat_metal_prices.find(params[:id]).destroy!
    redirect_back_or_to edit_zakat_profile_path, notice: t("zakat.flash.price_removed")
  end

  private
    def price_params
      params.require(:zakat_metal_price).permit(:metal, :date, :price_per_gram)
    end
end
