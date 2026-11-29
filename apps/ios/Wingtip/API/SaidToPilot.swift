import Foundation
import WingtipKit

// The app's own errors written for the pilot (WingtipKit's Problems says
// them): the phone's model's refusal and the speech recognizer's.
nonisolated extension AskRefused: SaidToPilot { var said: String { why } }
nonisolated extension SpeechSession.Refused: SaidToPilot { var said: String { errorDescription ?? "" } }
