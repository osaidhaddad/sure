class Zakat::PaymentsController < Zakat::BaseController
  before_action :require_profile!

  def create
    payment = Current.user.zakat_payments.new(payment_params.merge(currency: @profile.currency))

    if payment.save
      redirect_to zakat_path, notice: t("zakat.flash.payment_recorded")
    else
      redirect_to zakat_path, alert: payment.errors.full_messages.to_sentence
    end
  end

  def destroy
    Current.user.zakat_payments.find(params[:id]).destroy!
    redirect_to zakat_path, notice: t("zakat.flash.payment_removed")
  end

  private
    def payment_params
      params.require(:zakat_payment).permit(:amount, :paid_on, :hawl_end_on, :notes)
    end
end
