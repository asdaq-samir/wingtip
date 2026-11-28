package app.wingtipmaps.android.ai.functions

import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.EngineException
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

/**
 * One generic way in to the engine's rules the phones may ask (PhoneRules,
 * generated from the contract's "x-phones" marks; decision 0065): the
 * agent names a rule and gives its input as a JSON object, the engine on
 * the phone answers, and the answer goes back with its source. The agent
 * never works a figure out: it passes the engine's answer on. A rule not
 * on the list or an input that does not fit is refused with why.
 */
object EngineRules {
    /** An ask refused, in words the agent can say. */
    class Refused(message: String) : Exception(message)

    /** The rule's answer, `engine` being the call to the engine's `call(name, json)`. */
    fun ask(rule: String, input: String, engine: (String, String) -> String = Engine::callNative): EngineRuleEntity {
        val listed = PhoneRules.all.firstOrNull { it.name == rule }
            ?: throw Refused("$rule is not a rule this assistant may ask. The rules are: ${PhoneRules.all.joinToString { it.name }}.")
        val given = try {
            Engine.json.parseToJsonElement(input).jsonObject
        } catch (e: Exception) {
            throw Refused("The input of $rule must be a JSON object, as its schema says: ${listed.schema}")
        }
        val required = Engine.json.parseToJsonElement(listed.schema).jsonObject["required"]?.jsonArray.orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
        val missing = required.filter { given[it] == null || given[it] is JsonNull }
        if (missing.isNotEmpty()) throw Refused("The input of $rule lacks ${missing.joinToString()}; its schema: ${listed.schema}")
        val answer = try {
            engine(rule, JsonObject(given).toString())
        } catch (e: EngineException) {
            throw Refused(e.message ?: "$rule: the engine gave no answer")
        }
        return EngineRuleEntity(rule, answer, "the engine's $rule rule. ${listed.purpose}")
    }
}
