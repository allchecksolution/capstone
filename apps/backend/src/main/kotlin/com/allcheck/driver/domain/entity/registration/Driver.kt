package com.allcheck.driver.domain.entity.registration

import com.allcheck.driver.domain.vo.registration.BusinessOperatingStatus
import com.allcheck.driver.domain.vo.registration.DriverAccountStatus
import com.allcheck.driver.domain.vo.registration.DriverProfile
import com.allcheck.driver.domain.vo.registration.WorkType
import com.allcheck.driver.exception.DriverErrorCode
import com.allcheck.global.exception.BusinessException
import com.allcheck.global.exception.GlobalErrorCode
import jakarta.persistence.CascadeType
import jakarta.persistence.Column
import jakarta.persistence.Embedded
import jakarta.persistence.Entity
import jakarta.persistence.EnumType
import jakarta.persistence.Enumerated
import jakarta.persistence.FetchType
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.JoinColumn
import jakarta.persistence.OneToOne
import jakarta.persistence.Table
import jakarta.persistence.Version
import java.time.Instant

@Entity
@Table(name = "drivers")
class Driver(
    @Column(name = "account_id", nullable = false, unique = true, updatable = false) val accountId: Long,
    profile: DriverProfile,
    business: DriverBusiness,
    submittedAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "driver_id", nullable = false, updatable = false)
    var id: Long? = null
        protected set

    @Embedded
    var profile: DriverProfile = profile
        protected set

    @OneToOne(cascade = [CascadeType.ALL], fetch = FetchType.LAZY, orphanRemoval = true)
    @JoinColumn(name = "business_id", nullable = false, unique = true)
    var business: DriverBusiness = business
        protected set

    @Enumerated(EnumType.STRING)
    @Column(name = "account_status", nullable = false, length = 20)
    var accountStatus: DriverAccountStatus = DriverAccountStatus.PENDING_APPROVAL
        protected set

    @Column(name = "submitted_at", nullable = false)
    var submittedAt: Instant = submittedAt
        protected set

    @Column(name = "revision", nullable = false)
    var revision: Long = 1
        protected set

    @Column(name = "rejection_reason", length = 1000)
    var rejectionReason: String? = null
        protected set

    @Column(name = "rejected_at")
    var rejectedAt: Instant? = null
        protected set

    @Column(name = "withdrawn_at")
    var withdrawnAt: Instant? = null
        protected set

    @Version
    @Column(name = "version", nullable = false)
    var persistedVersion: Long? = null
        protected set

    val version: Long get() = (persistedVersion ?: 0) + 1

    init {
        require(business.operatingStatus == BusinessOperatingStatus.CONTINUING) { "Registration requires a verified continuing business." }
    }

    fun checkVersion(expectedVersion: Long) {
        if (version != expectedVersion) throw BusinessException(DriverErrorCode.VERSION_CONFLICT)
    }

    fun resubmit(profile: DriverProfile, business: DriverBusiness, now: Instant) {
        requireRejected()
        require(business.operatingStatus == BusinessOperatingStatus.CONTINUING)
        this.profile = profile
        this.business = business
        submittedAt = now
        revision++
        rejectionReason = null
        rejectedAt = null
        accountStatus = DriverAccountStatus.PENDING_APPROVAL
    }

    fun approve() {
        requirePending()
        if (business.operatingStatus != BusinessOperatingStatus.CONTINUING) throw BusinessException(DriverErrorCode.APPROVAL_PRECONDITION_FAILED)
        accountStatus = DriverAccountStatus.ACTIVATED
    }

    fun changeResidence(residence: String) {
        requireActive()
        val address = residence.trim()
        if (address.isEmpty() || address.length > 200) throw BusinessException(GlobalErrorCode.INVALID_INPUT_VALUE)
        if (profile.residence != address) profile = profile.withResidence(address)
    }

    fun changeDispatchCriteria(expectedVersion: Long, specialties: List<WorkType>, activityRegions: List<String>) {
        requireActive()
        val regions = activityRegions.map(String::trim)
        val validSpecialties = specialties.size in 1..3 && specialties.distinct().size == specialties.size
        val validRegions = regions.size in 1..20 && regions.distinct().size == regions.size && regions.all { it.isNotEmpty() && it.length <= 100 }
        if (!validSpecialties || !validRegions) throw BusinessException(GlobalErrorCode.INVALID_INPUT_VALUE)
        // An unchanged retry can return the current profile even after its first save advanced the version.
        if (profile.specialties == specialties && profile.activityRegions == regions) return
        checkVersion(expectedVersion)
        profile = profile.withDispatchCriteria(specialties, regions)
    }

    fun reject(reason: String, now: Instant) {
        requirePending()
        require(reason.isNotBlank() && reason.length <= 1000)
        accountStatus = DriverAccountStatus.REJECTED
        rejectionReason = reason
        rejectedAt = now
    }

    fun withdraw(now: Instant) {
        requireActive()
        accountStatus = DriverAccountStatus.WITHDRAWN
        withdrawnAt = now
    }

    fun requireActive() {
        if (accountStatus != DriverAccountStatus.ACTIVATED) throw BusinessException(DriverErrorCode.DRIVER_NOT_ACTIVE)
    }

    fun requireRejected() {
        if (accountStatus != DriverAccountStatus.REJECTED) throw BusinessException(DriverErrorCode.NOT_REJECTED)
    }

    private fun requirePending() {
        if (accountStatus != DriverAccountStatus.PENDING_APPROVAL) throw BusinessException(DriverErrorCode.DRIVER_ALREADY_DECIDED)
    }
}
