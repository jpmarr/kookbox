// Package protocol holds the wire-protocol helpers shared by the gateway and its tests.
package protocol

import kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"

// Version is the protocol major version this server speaks.
const Version = uint32(kookboxv1.ProtocolVersion_PROTOCOL_VERSION_V1)

// Check returns nil when env speaks this server's protocol version,
// otherwise the Reload envelope to send back before closing.
func Check(env *kookboxv1.Envelope) *kookboxv1.Envelope {
	if env.GetProtocol() == Version {
		return nil
	}
	return Reload()
}

// Reload builds the connection-scoped envelope telling a client to reload.
func Reload() *kookboxv1.Envelope {
	return &kookboxv1.Envelope{
		Protocol: Version,
		Body: &kookboxv1.Envelope_Event{Event: &kookboxv1.Event{
			Body: &kookboxv1.Event_Reload{Reload: &kookboxv1.Reload{ServerProtocol: Version}},
		}},
	}
}
