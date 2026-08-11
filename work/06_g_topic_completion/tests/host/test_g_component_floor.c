#include "g_measurement.h"
#include <math.h>
#include <stdio.h>

int main(void)
{
    if (GComponentPeakIsSignal(4.499999999)) return 1;
    if (!GComponentPeakIsSignal(4.5)) return 2;
    if (!GComponentPeakIsSignal(4.500000001)) return 3;
    if (GComponentPeakIsSignal(-4.5)) return 4;
    if (GComponentPeakIsSignal(NAN)) return 5;
    if (GComponentPeakIsSignal(INFINITY)) return 6;
    puts("G_COMPONENT_FLOOR_UNIT_PASS threshold_mvpk=4.500");
    return 0;
}
