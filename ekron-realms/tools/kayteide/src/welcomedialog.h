#ifndef WELCOMEDIALOG_H
#define WELCOMEDIALOG_H

#include <QDialog>

// Boot-time welcome screen: New File / Open File / Open Project, plus a
// Donate link. Closing it just records the choice in selectedAction() -
// MainWindow does the actual work afterwards.
class WelcomeDialog : public QDialog
{
    Q_OBJECT

public:
    enum class Action {
        None,
        NewFile,
        OpenFile,
        OpenProject,
    };

    explicit WelcomeDialog(QWidget *parent = nullptr);

    Action selectedAction() const { return m_action; }

private:
    Action m_action { Action::None };
};

#endif // WELCOMEDIALOG_H
