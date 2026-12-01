package com.allcheck.operations.coordination.infrastructure.dispatch

import com.allcheck.driver.DispatchDriver
import com.allcheck.driver.DriverDispatchOperations
import com.allcheck.operations.CandidateContext
import com.allcheck.operations.DriverCandidate
import com.allcheck.operations.DriverLookupException
import com.allcheck.operations.OperationsDrivers
import org.springframework.dao.RecoverableDataAccessException
import org.springframework.dao.TransientDataAccessException
import org.springframework.stereotype.Component
import org.springframework.transaction.CannotCreateTransactionException

@Component
class DriverDispatchAdapter(private val drivers: DriverDispatchOperations) : OperationsDrivers {
    override fun candidates(context: CandidateContext): List<DriverCandidate> = try {
        drivers.candidates(context.workType.name, context.observedAt)
            .map { it.toCandidate() }
    } catch (_: TransientDataAccessException) {
        throw DriverLookupException(retryable = true)
    } catch (_: RecoverableDataAccessException) {
        throw DriverLookupException(retryable = true)
    } catch (_: CannotCreateTransactionException) {
        throw DriverLookupException(retryable = true)
    }

    override fun lockForAcceptance(driverId: Long, context: CandidateContext): DriverCandidate? = drivers.lockCandidate(driverId, context.workType.name)?.toCandidate()

    private fun DispatchDriver.toCandidate() = DriverCandidate(driverId, longitude, latitude, measuredAt, locationValidity)
}
