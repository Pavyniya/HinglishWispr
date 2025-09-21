//
//  KeyboardExtensionViewController.swift
//  HinglishWisprKeyboard
//
//  The actual keyboard controller for the extension
//

import UIKit
import os.log

class KeyboardViewController: UIInputViewController {
    
    private var nextKeyboardButton: UIButton?
    private var debugLabel: UILabel?
    private let logger = OSLog(subsystem: "com.Praveenkumar.HinglishWispr.keyboard", category: "KeyboardViewController")
    
    override func updateViewConstraints() {
        os_log("updateViewConstraints called", log: logger, type: .debug)
        super.updateViewConstraints()
        
        // Add custom view sizing constraints here
    }
    
    override func viewDidLoad() {
        os_log("viewDidLoad started", log: logger, type: .info)
        
        do {
            super.viewDidLoad()
            os_log("super.viewDidLoad() completed", log: logger, type: .debug)
            
            setupUI()
            os_log("UI setup completed successfully", log: logger, type: .info)
            
        } catch {
            os_log("Error in viewDidLoad: %@", log: logger, type: .error, error.localizedDescription)
            setupEmergencyUI()
        }
    }
    
    private func setupUI() {
        os_log("Setting up keyboard UI", log: logger, type: .debug)
        
        // Set background color
        view.backgroundColor = UIColor.systemBackground
        os_log("Background color set", log: logger, type: .debug)
        
        // Create next keyboard button
        nextKeyboardButton = UIButton(type: .system)
        guard let button = nextKeyboardButton else {
            os_log("Failed to create next keyboard button", log: logger, type: .error)
            return
        }
        
        button.setTitle("Next Keyboard", for: .normal)
        button.setTitleColor(.systemBlue, for: .normal)
        button.backgroundColor = UIColor.systemGray6
        button.layer.cornerRadius = 8
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16)
        button.contentEdgeInsets = UIEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)
        button.translatesAutoresizingMaskIntoConstraints = false
        
        button.addTarget(self, action: #selector(handleNextKeyboard), for: .touchUpInside)
        os_log("Next keyboard button configured", log: logger, type: .debug)
        
        // Create debug label
        debugLabel = UILabel()
        guard let label = debugLabel else {
            os_log("Failed to create debug label", log: logger, type: .error)
            return
        }
        
        label.text = "HinglishWispr Keyboard - Debug Mode"
        label.font = UIFont.systemFont(ofSize: 12)
        label.textColor = .systemGray
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        
        // Add views to hierarchy
        view.addSubview(button)
        view.addSubview(label)
        os_log("Views added to hierarchy", log: logger, type: .debug)
        
        // Setup constraints
        setupConstraints()
        os_log("Constraints set up", log: logger, type: .debug)
    }
    
    private func setupConstraints() {
        guard let button = nextKeyboardButton, let label = debugLabel else {
            os_log("Cannot setup constraints - missing views", log: logger, type: .error)
            return
        }
        
        NSLayoutConstraint.activate([
            // Debug label at top
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            
            // Next keyboard button at bottom left
            button.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            button.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            button.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    private func setupEmergencyUI() {
        os_log("Setting up emergency UI", log: logger, type: .info)
        
        view.backgroundColor = UIColor.systemRed.withAlphaComponent(0.1)
        
        let errorLabel = UILabel()
        errorLabel.text = "Keyboard Error - Check Console"
        errorLabel.textColor = .systemRed
        errorLabel.textAlignment = .center
        errorLabel.font = UIFont.systemFont(ofSize: 14)
        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        
        view.addSubview(errorLabel)
        
        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }
    
    @objc private func handleNextKeyboard() {
        os_log("Next keyboard button tapped", log: logger, type: .info)
        
        do {
            advanceToNextInputMode()
            os_log("Successfully advanced to next input mode", log: logger, type: .info)
        } catch {
            os_log("Error advancing to next input mode: %@", log: logger, type: .error, error.localizedDescription)
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        os_log("viewWillAppear called", log: logger, type: .debug)
        super.viewWillAppear(animated)
    }
    
    override func viewDidAppear(_ animated: Bool) {
        os_log("viewDidAppear called", log: logger, type: .debug)
        super.viewDidAppear(animated)
        
        // Update debug info
        updateDebugInfo()
    }
    
    private func updateDebugInfo() {
        guard let label = debugLabel else { return }
        
        let hasFullAccess = hasFullAccess
        let needsSwitch = needsInputModeSwitchKey
        
        label.text = "HinglishWispr | Full Access: \(hasFullAccess) | Switch: \(needsSwitch)"
        
        os_log("Debug info - Full Access: %@, Needs Switch: %@", 
               log: logger, type: .info, 
               hasFullAccess ? "YES" : "NO", 
               needsSwitch ? "YES" : "NO")
    }
    
    override func viewWillLayoutSubviews() {
        os_log("viewWillLayoutSubviews called", log: logger, type: .debug)
        
        // Hide/show next keyboard button based on need
        nextKeyboardButton?.isHidden = !needsInputModeSwitchKey
        
        super.viewWillLayoutSubviews()
    }
    
    override func textWillChange(_ textInput: UITextInput?) {
        os_log("textWillChange called", log: logger, type: .debug)
        super.textWillChange(textInput)
    }
    
    override func textDidChange(_ textInput: UITextInput?) {
        os_log("textDidChange called", log: logger, type: .debug)
        super.textDidChange(textInput)
        
        // Update button appearance based on keyboard appearance
        updateAppearance()
    }
    
    private func updateAppearance() {
        guard let button = nextKeyboardButton else { return }
        
        let proxy = textDocumentProxy
        let isDark = proxy.keyboardAppearance == .dark
        
        if isDark {
            button.setTitleColor(.white, for: .normal)
            button.backgroundColor = UIColor.systemGray5
            view.backgroundColor = UIColor.systemBackground
        } else {
            button.setTitleColor(.systemBlue, for: .normal)
            button.backgroundColor = UIColor.systemGray6
            view.backgroundColor = UIColor.systemBackground
        }
        
        os_log("Updated appearance for %@ mode", log: logger, type: .debug, isDark ? "dark" : "light")
    }
    
    // MARK: - Error Handling
    
    override func viewDidDisappear(_ animated: Bool) {
        os_log("viewDidDisappear called", log: logger, type: .debug)
        super.viewDidDisappear(animated)
    }
    
    deinit {
        os_log("KeyboardViewController deinit called", log: logger, type: .info)
    }
}
