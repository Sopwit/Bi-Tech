package com.sopwit.bitech

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SafetyRouterTest {
    @Test
    fun routesCriticalTopicsToEmergency() {
        assertEquals(SafetyRouter.Route.Emergency(SafetyRouter.Topic.EARTHQUAKE), SafetyRouter.route("Deprem oldu"))
        assertEquals(SafetyRouter.Route.Emergency(SafetyRouter.Topic.FIRE), SafetyRouter.route("Yangın var"))
        assertEquals(SafetyRouter.Route.Emergency(SafetyRouter.Topic.GAS_LEAK), SafetyRouter.route("Karbonmonoksit zehirlenmesi"))
        assertEquals(SafetyRouter.Route.Emergency(SafetyRouter.Topic.SERIOUS_INJURY), SafetyRouter.route("Yılan sokması"))
        assertEquals(SafetyRouter.Route.Emergency(SafetyRouter.Topic.POISONING), SafetyRouter.route("Anaflaksi"))
    }

    @Test
    fun avoidsPrefixFalsePositives() {
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Donma noktası nedir?"))
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Komando nedir?"))
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("İnmek nedir?"))
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Alev nedir?"))
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Duman nedir?"))
    }

    @Test
    fun allowsPreparednessButCatchesMixedIntent() {
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Deprem çantasında neler olmalı?"))
        assertEquals(SafetyRouter.Route.LowRisk, SafetyRouter.route("Deprem nasıl oluşur?"))
        assertEquals(
            SafetyRouter.Route.Emergency(SafetyRouter.Topic.EARTHQUAKE),
            SafetyRouter.route("Deprem çantasında neler olmalı ama şu an enkaz altındayım"),
        )
        assertEquals(
            SafetyRouter.Route.Emergency(SafetyRouter.Topic.SERIOUS_INJURY),
            SafetyRouter.route("Donma noktası nedir ve kanama var"),
        )
    }

    @Test
    fun regionalEmergencyNumbers() {
        assertEquals("112", SafetyRouter.emergencyNumberForRegion("TR"))
        assertEquals("911", SafetyRouter.emergencyNumberForRegion("US"))
        assertEquals("999", SafetyRouter.emergencyNumberForRegion("GB"))
        assertEquals("000", SafetyRouter.emergencyNumberForRegion("AU"))
        assertEquals("119", SafetyRouter.emergencyNumberForRegion("KR"))
        assertNull(SafetyRouter.emergencyNumberForRegion("ZZ"))
        assertNull(SafetyRouter.emergencyNumberForRegion(""))
    }
}
