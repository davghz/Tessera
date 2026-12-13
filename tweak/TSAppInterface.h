#import "TSTweak.h"

BOOL TSAppInterfaceStart(NSString *bundleIdentifier);
TSResourceMatch *TSAppInterfaceMatch(TSResourceRequest *request);
void TSSetAppInterfaceEnabled(BOOL enabled);
void TSInstallNamedClients(BOOL interfaceOnly);
void TSFlushNamedClients(void);
