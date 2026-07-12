#include "welcomedialog.h"

#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QPushButton>
#include <QPixmap>
#include <QFont>
#include <QFrame>
#include <QDesktopServices>
#include <QUrl>
#include <QApplication>

namespace {
// TODO: replace with the real Stripe Payment Link / Checkout URL before
// shipping a release build (e.g. https://buy.stripe.com/xxxxxxxxxxxx).
const char *const kDonateUrl = "https://example.com/donate-placeholder";
}

WelcomeDialog::WelcomeDialog(QWidget *parent)
    : QDialog(parent)
{
    setWindowTitle(tr("Welcome to KayteIDE"));
    setModal(true);
    setFixedSize(460, 360);

    auto *root = new QVBoxLayout(this);
    root->setContentsMargins(32, 28, 32, 24);
    root->setSpacing(16);

    // ── Logo + title ──────────────────────────────────────────────────────────
    auto *logoLabel = new QLabel(this);
    const QPixmap logo(QStringLiteral(":/icons/kayte.png"));
    if (!logo.isNull())
        logoLabel->setPixmap(logo.scaledToHeight(72, Qt::SmoothTransformation));
    logoLabel->setAlignment(Qt::AlignHCenter);
    root->addWidget(logoLabel);

    auto *titleLabel = new QLabel(tr("KayteIDE"), this);
    QFont titleFont = titleLabel->font();
    titleFont.setPointSize(titleFont.pointSize() + 8);
    titleFont.setBold(true);
    titleLabel->setFont(titleFont);
    titleLabel->setAlignment(Qt::AlignHCenter);
    root->addWidget(titleLabel);

    auto *subtitleLabel = new QLabel(
        tr("Version %1 — The Kayte Language IDE").arg(QApplication::applicationVersion()),
        this);
    subtitleLabel->setAlignment(Qt::AlignHCenter);
    subtitleLabel->setStyleSheet(QStringLiteral("color: palette(mid);"));
    root->addWidget(subtitleLabel);

    root->addSpacing(8);

    // ── New / Open actions ────────────────────────────────────────────────────
    auto makeActionButton = [this](const QString &text) {
        auto *btn = new QPushButton(text, this);
        btn->setMinimumHeight(36);
        return btn;
    };

    auto *newFileBtn     = makeActionButton(tr("New File"));
    auto *openFileBtn     = makeActionButton(tr("Open File..."));
    auto *openProjectBtn = makeActionButton(tr("Open Project..."));

    root->addWidget(newFileBtn);
    root->addWidget(openFileBtn);
    root->addWidget(openProjectBtn);

    connect(newFileBtn, &QPushButton::clicked, this, [this]() {
        m_action = Action::NewFile;
        accept();
    });
    connect(openFileBtn, &QPushButton::clicked, this, [this]() {
        m_action = Action::OpenFile;
        accept();
    });
    connect(openProjectBtn, &QPushButton::clicked, this, [this]() {
        m_action = Action::OpenProject;
        accept();
    });

    root->addStretch(1);

    auto *separator = new QFrame(this);
    separator->setFrameShape(QFrame::HLine);
    separator->setFrameShadow(QFrame::Sunken);
    root->addWidget(separator);

    // ── Donate + Skip row ─────────────────────────────────────────────────────
    auto *bottomRow = new QHBoxLayout();

    auto *donateBtn = new QPushButton(tr("♥ Donate"), this);
    donateBtn->setStyleSheet(QStringLiteral(
        "QPushButton { color: #d6336c; font-weight: bold; border: none; }"
        "QPushButton:hover { text-decoration: underline; }"));
    donateBtn->setCursor(Qt::PointingHandCursor);
    donateBtn->setFlat(true);
    connect(donateBtn, &QPushButton::clicked, this, []() {
        QDesktopServices::openUrl(QUrl(QString::fromLatin1(kDonateUrl)));
    });
    bottomRow->addWidget(donateBtn);

    bottomRow->addStretch(1);

    auto *skipBtn = new QPushButton(tr("Skip"), this);
    skipBtn->setDefault(true);
    connect(skipBtn, &QPushButton::clicked, this, [this]() {
        m_action = Action::None;
        accept();
    });
    bottomRow->addWidget(skipBtn);

    root->addLayout(bottomRow);
}
