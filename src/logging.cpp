#include "logging.h"

// Logging category for the AI Usage Visualizer plasmoid.
//
// Filtering rules (in ~/.config/QtProject/qtlogging.ini or env):
//   QT_LOGGING_RULES="ai.usage=false"            # silence everything
//   QT_LOGGING_RULES="ai.usage.debug=false"      # silence debug chatter
//
// By default Qt disables debug messages in release builds, so the parsed-limit
// notices do not pollute journald on end-user systems.
Q_LOGGING_CATEGORY(aiUsage, "ai.usage", QtMsgType::QtWarningMsg)
