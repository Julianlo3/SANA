import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Table `donation`: stores successful Wompi donation transactions.
 */
@Entity({ name: 'donation' })
export class Donation {
  @PrimaryGeneratedColumn({ name: 'don_id' })
  donId!: number;

  @Column({ name: 'don_wompi_transaction_id', type: 'varchar', length: 100, unique: true })
  donWompiTransactionId!: string;

  @Column({ name: 'don_reference', type: 'varchar', length: 100 })
  donReference!: string;

  /** Gross amount paid by the donor in Wompi, in integer cents. */
  @Column({ name: 'don_amount_in_cents', type: 'bigint' })
  donAmountInCents!: string;

  /** Estimated Wompi variable fee (2.65%), in integer cents (0 when not APPROVED). */
  @Column({ name: 'don_percentage_fee_in_cents', type: 'bigint', default: '0' })
  donPercentageFeeInCents!: string;

  /** Estimated Wompi fixed fee ($700 COP), in integer cents (0 when not APPROVED). */
  @Column({ name: 'don_fixed_fee_in_cents', type: 'bigint', default: '0' })
  donFixedFeeInCents!: string;

  /** Estimated VAT (19% over Wompi fee), in integer cents (0 when not APPROVED). */
  @Column({ name: 'don_iva_in_cents', type: 'bigint', default: '0' })
  donIvaInCents!: string;

  /** Estimated total Wompi fee + VAT (`percentage + fixed + iva`), in integer cents. */
  @Column({ name: 'don_fee_in_cents', type: 'bigint', default: '0' })
  donFeeInCents!: string;

  /** Actual net amount received by the foundation (`gross - fee`), in integer cents. */
  @Column({ name: 'don_net_amount_in_cents', type: 'bigint', default: '0' })
  donNetAmountInCents!: string;

  @Column({ name: 'don_currency', type: 'varchar', length: 5, default: 'COP' })
  donCurrency!: string;

  @Column({ name: 'don_status', type: 'varchar', length: 30 })
  donStatus!: string;

  @Column({ name: 'don_payment_method_type', type: 'varchar', length: 50, nullable: true })
  donPaymentMethodType!: string | null;

  @Column({ name: 'don_donor_email', type: 'varchar', length: 150, nullable: true })
  donDonorEmail!: string | null;

  @Column({ name: 'don_donor_full_name', type: 'varchar', length: 200, nullable: true })
  donDonorFullName!: string | null;

  @Column({ name: 'don_environment', type: 'varchar', length: 20, default: 'test' })
  donEnvironment!: string;

  @Column({
    name: 'don_wompi_created_at',
    type: 'timestamptz',
    nullable: true,
  })
  donWompiCreatedAt!: Date | null;

  @Column({
    name: 'don_created_at',
    type: 'timestamptz',
    default: () => 'CURRENT_TIMESTAMP',
  })
  donCreatedAt!: Date;

  @Column({ name: 'don_terms_pd_id', type: 'integer', nullable: true })
  donTermsPdId!: number | null;

  @Column({ name: 'don_terms_accepted_at', type: 'timestamptz', nullable: true })
  donTermsAcceptedAt!: Date | null;

  @Column({ name: 'don_ip_address', type: 'varchar', length: 50, nullable: true })
  donIpAddress!: string | null;
}
