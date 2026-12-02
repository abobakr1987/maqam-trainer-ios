import SwiftUI

/// The app's top-level tabs: five, so everything fits the tab bar
/// with no "More" overflow. Everything about one maqam lives on
/// that maqam's own page (reached from «المقامات»); the other tabs
/// are the shared gym (the live coach), transitions, the course
/// path, and the piano.
enum AppTab: Hashable {
    case maqams, coach, transitions, course, piano
}

/// Cross-tab requests: a maqam page (or a course step) can ask the
/// coach to pre-select a maqam, or ask the maqam list to open one
/// maqam's page directly.
final class AppState: ObservableObject {
    @Published var coachMaqamID: String?
    @Published var openMaqamID: String?
}

struct ContentView: View {
    @StateObject private var engine = AudioEngine()
    @StateObject private var courseProgress = CourseProgress()
    @StateObject private var pianoProgress = PianoProgress()
    @StateObject private var appState = AppState()
    @State private var selectedTab: AppTab = .maqams

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationView {
                MaqamListView(selectedTab: $selectedTab)
            }
            .tabItem { Label("المقامات", systemImage: "music.note.list") }
            .tag(AppTab.maqams)

            NavigationView {
                CoachView()
            }
            .tabItem { Label("المدرب اللايف", systemImage: "mic.fill") }
            .tag(AppTab.coach)

            NavigationView {
                TransitionsView()
            }
            .tabItem { Label("الانتقالات", systemImage: "arrow.left.arrow.right") }
            .tag(AppTab.transitions)

            NavigationView {
                CoursePathView(selectedTab: $selectedTab)
            }
            .tabItem { Label("مسار الإتقان", systemImage: "map.fill") }
            .tag(AppTab.course)

            NavigationView {
                PianoView(selectedTab: $selectedTab)
            }
            .tabItem { Label("البيانو", systemImage: "pianokeys") }
            .tag(AppTab.piano)
        }
        .environmentObject(engine)
        .environmentObject(courseProgress)
        .environmentObject(pianoProgress)
        .environmentObject(appState)
    }
}

/// The nine maqams as one simple list. Tapping a maqam opens its
/// page — the single home for that maqam: the teacher's recorded
/// voice (scale + phrase), the written lesson, a jump into the
/// live coach pre-set to it, and its piano keys. Nothing about a
/// maqam lives anywhere else.
struct MaqamListView: View {
    @Binding var selectedTab: AppTab
    @EnvironmentObject private var appState: AppState
    @State private var navSelection: String?
    private let library = TeacherAudioLibrary()

    var body: some View {
        List {
            ForEach(Maqam.all) { maqam in
                NavigationLink(tag: maqam.id, selection: $navSelection) {
                    MaqamPage(maqam: maqam, selectedTab: $selectedTab)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(maqam.nameArabic)
                            .font(.headline)
                        Text("الركوز \(maqam.tonicName) · \(maqam.degreeNames.joined(separator: " · "))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .environment(\.layoutDirection, .leftToRight)
                        if library.url(forMaqamID: maqam.id, kind: .scale) == nil {
                            Text("السلّم الصوتي بيتحضّر")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("المقامات")
        .onAppear { applyOpenRequest() }
        .onChange(of: appState.openMaqamID) { _ in applyOpenRequest() }
    }

    private func applyOpenRequest() {
        guard let id = appState.openMaqamID else { return }
        appState.openMaqamID = nil
        navSelection = id
    }
}

// MARK: - Piano progress

/// Completed piano / music-theory lessons, persisted the same way
/// as the maqam course path's progress.
final class PianoProgress: ObservableObject {
    @Published private(set) var completed: Set<String> = []
    private let key = "pianopath.completed.v1"

    init() {
        completed = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    func isDone(_ id: String) -> Bool { completed.contains(id) }

    func toggle(_ id: String) {
        if completed.contains(id) { completed.remove(id) } else { completed.insert(id) }
        UserDefaults.standard.set(Array(completed), forKey: key)
    }
}

// MARK: - Piano hub

/// The piano tab: a complete piano curriculum from zero to
/// professional (scales, chords, finger exercises, solo playing),
/// a music-foundations path in Arabic (what a note, a scale and a
/// chord are, and each one's role in a song), and free-play pianos.
struct PianoView: View {
    @Binding var selectedTab: AppTab
    @EnvironmentObject private var progress: PianoProgress
    @State private var section: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                Text("منهج البيانو").tag(0)
                Text("أساسيات المزيكا").tag(1)
                Text("عزف حر").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(8)

            if section == 2 {
                FreePianoView()
            } else {
                List {
                    ForEach(section == 0 ? PianoCurriculum.stages : PianoCurriculum.theory) { stage in
                        Section {
                            ForEach(stage.lessons) { lesson in
                                NavigationLink {
                                    PianoLessonView(lesson: lesson, selectedTab: $selectedTab)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: progress.isDone(lesson.id)
                                              ? "checkmark.circle.fill" : "circle")
                                            .foregroundColor(progress.isDone(lesson.id) ? .green : .secondary)
                                        Text(lesson.title)
                                    }
                                }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stage.title)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(stage.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .textCase(nil)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("البيانو والمزيكا")
    }
}

/// Free play: the selected maqam's exact quarter-tone key strip
/// (the original piano tab) plus a two-octave chromatic keyboard.
struct FreePianoView: View {
    @EnvironmentObject private var engine: AudioEngine
    @State private var selectedMaqam: Maqam = Maqam.all[0]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Picker("المقام", selection: $selectedMaqam) {
                    ForEach(Maqam.all) { maqam in
                        Text(maqam.nameArabic).tag(maqam)
                    }
                }
                .pickerStyle(.menu)

                Text("دوس على أي درجة وهتسمعها بتونها بالظبط — أرباع التون محسوبة بالسنت.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                HStack(spacing: 4) {
                    ForEach(Array(selectedMaqam.scaleCents.enumerated()), id: \.offset) { index, cents in
                        Button {
                            engine.playTone(frequency: selectedMaqam.frequency(forDegree: index),
                                            duration: 0.7)
                        } label: {
                            VStack {
                                Spacer()
                                Text(selectedMaqam.noteName(forDegree: index))
                                    .font(.caption2)
                                    .foregroundColor(.black)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .background(cents % 100 == 50 ? Color.yellow.opacity(0.55) : Color.white)
                            .border(Color.black.opacity(0.6), width: 1)
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button("🔊 اسمع السلّم كامل") {
                    engine.playScale(of: selectedMaqam)
                }
                .buttonStyle(.borderedProminent)

                Divider()

                PianoListenView()

                Divider()

                Text("بيانو حر — أوكتافان كاملان")
                    .font(.headline)
                ChromaticKeyboard { midi in
                    engine.playTone(frequency: midiFrequency(midi))
                }
                Text("المفاتيح السوداء هي أنصاف التون (الدييز والبيمول). أسماء النغمات بالإنجليزية A B C D E F G.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}

// MARK: - Piano lesson model

enum PianoLessonKind {
    case info
    case guided(notes: [Int], fingers: [Int]?)
    case chord(notes: [Int])
    case chordVariants([[Int]])
    case progression([(String, [Int])])
    case findNotes(pitchClass: Int, name: String)
    case maqamJump(maqamID: String)
    case scaleVsChordDemo
    case intervalDemo
    case majorMinorDemo
    case staffRead(notes: [Int])
    case staffQuiz
    case scaleExplorer
    case metronome
    case earNotes
    case chordExplorer
}

struct PianoLesson: Identifiable {
    let id: String
    let title: String
    let body: String
    let kind: PianoLessonKind
}

struct PianoStage: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let lessons: [PianoLesson]
}

/// Exact frequency of a MIDI note number.
func midiFrequency(_ midi: Int) -> Double {
    440.0 * pow(2.0, Double(midi - 69) / 12.0)
}

// MARK: - Curriculum data

enum PianoCurriculum {

    // MARK: Music foundations (أساسيات المزيكا)

    static let theory: [PianoStage] = [
        PianoStage(
            id: "th-sound", title: "القسم ١: الصوت والنغمة",
            subtitle: "المزيكا بتتبني من إيه أصلًا؟",
            lessons: [
                PianoLesson(
                    id: "th1", title: "إيه هي النغمة؟",
                    body: """
                    كل صوت في الدنيا اهتزاز. لما الاهتزاز يبقى منتظم وسريع بيتسمع كنغمة موسيقية، وسرعة الاهتزاز اسمها «التردد» وبتتقاس بالهرتز (Hz).

                    • التردد أعلى = النغمة أحدّ (أرفع).
                    • التردد أقل = النغمة أغلظ (أتقل).

                    نغمة A اللي في نص البيانو ترددها 440 Hz، وهي المرجع العالمي اللي كل الآلات بتتظبط عليه. ودنك بتميّز النغمات زي ما عينك بتميّز الألوان بالظبط، وبتتدرّب بالممارسة.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th2", title: "الأبعاد: نصف التون والتون وربع التون",
                    body: """
                    «البعد» هو المسافة بين نغمتين، وهو وحدة البناء الأساسية في المزيكا كلها:

                    • نصف التون: أصغر مسافة على البيانو — من مفتاح للمفتاح اللي جنبه مباشرة (أبيض لأسود أو العكس). البيانو كله متقسّم أنصاف تون.
                    • التون الكامل: نصفين ورا بعض (من C إلى D مثلًا).
                    • ربع التون: نصف نصف التون! مش موجود على البيانو العادي، وهو سرّ المزيكا الشرقية: نغمات زي E نصف بيمول في الراست والسيكاه.

                    جرّب تسمع التلاتة وقارن إحساس ودنك بكل بعد.
                    """,
                    kind: .intervalDemo),
                PianoLesson(
                    id: "th3", title: "أسماء النغمات والدييز والبيمول",
                    body: """
                    النغمات الأساسية سبعة وبتتسمى بحروف إنجليزية: A B C D E F G، وبعدين بتتكرر نفس الأسماء في الأوكتاف اللي بعده (الأوكتاف = ١٢ نصف تون).

                    • الدييز (#): بيرفع النغمة نصف تون (C# = المفتاح الأسود اللي بعد C).
                    • البيمول (b): بينزّل النغمة نصف تون (Bb = المفتاح الأسود اللي قبل B).
                    • نصف البيمول: بينزّل ربع تون بس — علامة شرقية مش موجودة على البيانو، وهتسمعها في المقامات هنا بتونها المضبوط.

                    على البيانو: المفاتيح البيضاء هي النغمات الأساسية، والسوداء هي اللي بينها.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "th-scale", title: "القسم ٢: السلّم والمقام",
            subtitle: "الطريق اللي اللحن بيمشي عليه",
            lessons: [
                PianoLesson(
                    id: "th4", title: "إيه هو السلّم؟",
                    body: """
                    السلّم هو مجموعة نغمات مرتّبة من الغليظ للحادّ (أو العكس)، واللحن بيتركّب منها.

                    السلّم الغربي المشهور نوعان: الكبير (الماجور) شكله ثابت: تون، تون، نصف، تون، تون، تون، نصف — والصغير (المينور) ترتيب أبعاده مختلف فإحساسه حزين أكتر.

                    الفكرة المهمة: السلّم مش لحن، السلّم هو «خريطة» النغمات المسموحة. الملحن بيختار السلّم الأول، وبعدين يبني اللحن من نغماته. عشان كده أي أغنية ليها سلّم/مقام واحد أساسي بترجع له مهما سافرت.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th5", title: "إيه هو المقام؟ وإيه فرقه عن السلّم؟",
                    body: """
                    المقام هو النسخة الشرقية الأغنى من فكرة السلّم. الاتنين مجموعة نغمات، لكن المقام أكتر من مجرد نغمات:

                    • فيه أرباع تون مش موجودة في السلالم الغربية.
                    • بيتبني من «جنسين»: جنس أصل (النغمات اللي تحت) وجنس فرع (اللي فوق).
                    • ليه «سير»: طريقة صعود وهبوط معتادة، نغمات بيقف عليها ونغمات بيعدّي عليها بسرعة.
                    • ليه «ركوز»: النغمة اللي بيستقر عليها وبيقفل عليها — بيته اللي بيرجع له.
                    • وليه شخصية وإحساس: الراست فخم، الصبا حزين جدًا، الحجاز شرقي صريح.

                    السلّم الغربي خريطة نغمات، أما المقام فهو خريطة + قواعد مرور + عنوان بيت.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th6", title: "الأجناس: لبنات بناء المقام",
                    body: """
                    الجنس هو مجموعة ٤ نغمات (أحيانًا ٣ أو ٥) بأبعاد ثابتة، وهو وحدة بناء المقامات:

                    • جنس الراست: ٢٠٠، ١٥٠، ١٥٠ سنت (فيه ربع تون).
                    • جنس الحجاز: ١٠٠، ٣٠٠، ١٠٠ (البعد الكبير المميز في النص).
                    • جنس النهاوند: ٢٠٠، ١٠٠، ٢٠٠.
                    • جنس الكرد: ١٠٠، ٢٠٠، ٢٠٠.

                    كل مقام = جنس أصل على الركوز + جنس فرع فوقه. الراست مثلًا = راست على C + راست على G. لو حفظت الأجناس الأربعة المشهورة، بقيت تقدر تفكّ أي مقام تسمعه.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "th-chord", title: "القسم ٣: الكورد والهارموني",
            subtitle: "النغمات لما تتسمع مع بعض",
            lessons: [
                PianoLesson(
                    id: "th7", title: "إيه هو الكورد؟",
                    body: """
                    الكورد هو ٣ نغمات أو أكتر بيتعزفوا مع بعض في نفس اللحظة.

                    أشهر كورد بيتبني من درجات السلّم ١ و٣ و٥: خد أول نغمة في السلّم، وسيب اللي بعدها وخد اللي بعدها، وسيب واحدة وخد اللي بعدها — بقى عندك كورد. كورد C مثلًا = C وE وG.

                    الكورد الواحد ليه اسم (اسم نغمته الأساسية) وليه إحساس: الكبير مفرح ومستقر، والصغير حزين وناعم — والفرق بينهم نصف تون واحد بس في النغمة الوسطانية، هتسمعه بنفسك في الدرس اللي بعد الجاي.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th8", title: "الفرق بين السلّم والكورد — ودور كل واحد في الأغنية",
                    body: """
                    ده أهم درس في الأساسيات كلها:

                    السلّم أفقي: نغمات ورا بعض في الزمن، واحدة تخلص والتانية تبدأ. منه بيتبني «اللحن» — الحاجة اللي المغني بيغنّيها واللي بتفضل فاكرها من الأغنية.

                    الكورد رأسي: نغمات مع بعض في نفس اللحظة. منه بتتبني «المصاحبة» — الأرضية اللي اللحن واقف عليها، وهي شغل البيانو والأورج والجيتار.

                    تشبيه يقرّبها: السلّم هو الطريق، واللحن هو العربية اللي ماشية عليه، والكوردات هي البيوت والمحطات على جانبي الطريق — اللحن بيعدّي عليها وبيقف يرتاح عند بعضها، وأهم محطة هي بيت الأغنية: كورد الركوز اللي بتقفل عليه.

                    في الأغنية: المغني شغله السلّم/المقام (لحن أفقي)، والفرقة تحتُه شغلها الكوردات (مصاحبة رأسية). اسمع تحت: نفس النغمات C وE وG — مرة ورا بعض (لحن) ومرة مع بعض (كورد).
                    """,
                    kind: .scaleVsChordDemo),
                PianoLesson(
                    id: "th9", title: "الكورد الكبير والصغير — نصف تون بيغيّر الإحساس",
                    body: """
                    كورد C الكبير = C وE وG. كورد C الصغير = C وEb وG. الفرق: النغمة الوسطانية نزلت نصف تون بس.

                    النتيجة؟ الإحساس كله اتقلب من فرح واستقرار لحزن وهدوء. دي قوة الهارموني: تغيير نصف تون في المصاحبة بيغيّر مزاج الأغنية وهي نفس اللحن.

                    اسمع الاتنين ورا بعض ولاحظ الفرق بنفسك.
                    """,
                    kind: .majorMinorDemo),
                PianoLesson(
                    id: "th10", title: "ليه المزيكا الشرقية الأصلية مفيهاش كوردات؟",
                    body: """
                    المزيكا الشرقية التقليدية «أحادية اللحن»: كل الآلات والمغني بيلعبوا نفس الخط اللحني مع بعض (مع زخارف مختلفة)، ومفيش مصاحبة هارمونية تحتها. القوة كلها في اللحن نفسه وفي المقام والإيقاع.

                    الكوردات دخلت المزيكا العربية مع الأورج والكيبورد والتوزيع الحديث في القرن العشرين، وبقت أساسية في الأغاني الحديثة والبوب.

                    وده يفسّر ملحوظة مهمة على البيانو: أرباع تون المقامات مش موجودة على البيانو أصلًا، فمصاحبة المقامات على البيانو/الأورج بتستخدم كوردات من النغمات العادية القريبة — هتتعلمها عملي في مرحلة الكوردات من منهج البيانو.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "th-song", title: "القسم ٤: الإيقاع وبناء الأغنية",
            subtitle: "الزمن، والقفلة، ومين بيعمل إيه",
            lessons: [
                PianoLesson(
                    id: "th11", title: "الإيقاع والميزان",
                    body: """
                    الإيقاع هو نبض الأغنية المنتظم — زي نبض القلب. والميزان هو تجميع النبضات في مجموعات: أشهر ميزان ٤/٤ يعني كل مجموعة ٤ ضربات، وهو ميزان أغلب الأغاني.

                    الإيقاعات الشرقية ليها أسماء وشخصيات، وبتتبني من صوتين أساسيين على الرق/الطبلة: «دُم» (غليظ، في النص) و«تَك» (حادّ، على الطرف):

                    • الوحدة الكبيرة (٤/٤): دُم دُم — تَك | دُم — تَك —.
                    • المصمودي والبلدي والوحدة الصغيرة: ترتيبات مختلفة لنفس الدم والتك.

                    المغني الشاطر بيغنّي «على» الإيقاع مش قبله ولا بعده — حسّ النبض بجسمك قبل ما تتكلم في اللحن.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th12", title: "أجزاء الأغنية — ومين بيعمل إيه",
                    body: """
                    الأغنية العربية الكلاسيكية بتتبني من:

                    • المذهب: الجزء الرئيسي اللي بيبدأ الأغنية ويرجع بعد كل كوبليه — هو «عنوان» الأغنية.
                    • الكوبليهات: أجزاء جديدة بلحن مختلف نسبيًا بين كل مذهب والتاني.
                    • اللازمة: جملة موسيقية قصيرة بتتكرر بين الأجزاء وتربطهم.

                    والأدوار: «الملحّن» بيخترع اللحن من المقام، و«الموزّع» بيختار الكوردات والآلات والمصاحبة، و«المغنّي» بيأدّي اللحن بصوته وزخارفه. فهمك للتلاتة بيخليك تسمع أي أغنية بطبقات: لحن فوق، ومصاحبة تحت، وإيقاع شايلهم.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th13", title: "الركوز والقفلة",
                    body: """
                    كل أغنية ليها «بيت»: نغمة الركوز بتاعة مقامها. اللحن بيسافر بعيد عنها، يطلع وينزل ويزور نغمات تانية، لكن ودنك طول الوقت حاسّة إن فيه بيت لازم يرجع له.

                    «القفلة» هي جملة النهاية اللي بترجع باللحن للركوز وبتحسسك إن الكلام خلص. القفلة الضعيفة بتسيب إحساس إن الأغنية وقعت مش خلصت.

                    تدريب سمعي: وانت بتسمع أي أغنية، حاول تلقط لحظة الرجوع للبيت في آخر كل جملة — دي مهارة «السير» اللي المدرب اللايف بيدرّبك عليها بصوتك.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "th14", title: "الانتقال بين المقامات (التحويل)",
                    body: """
                    المغنّي والملحّن الشاطر مش بيقعد في مقام واحد طول الأغنية: بينتقل لمقام قريب في الكوبليه ويرجع للأصلي في المذهب — زي ما تسافر مدينة جنبك وترجع بيتك.

                    الانتقال بيحصل عادة على نغمة مشتركة بين المقامين (محطة وصل)، وأشهر الانتقالات بين المقامات اللي بتشارك نفس الأجناس أو نفس الركوز.

                    تبويب «الانتقالات» في الأب ده بيدرّب ودنك وصوتك على الانتقالات دي بتمارين متسجلة بصوتك انت.
                    """,
                    kind: .info),
            ]),
    ]
}

extension PianoCurriculum {

    // MARK: Piano curriculum (منهج البيانو — من الصفر للاحتراف)

    static var stages: [PianoStage] { [
        PianoStage(
            id: "p0", title: "المرحلة ٠: البداية الصح",
            subtitle: "قبل ما تعزف أول نغمة",
            lessons: [
                PianoLesson(
                    id: "p0-1", title: "قعدتك ويدك على البيانو",
                    body: """
                    قبل أي نغمة، جسمك هو أول آلة:

                    • اقعد في نص الكرسي، ضهرك مستقيم، وقدميك ثابتة على الأرض.
                    • الساعد في مستوى المفاتيح تقريبًا — لا إيدك طالعة من فوق ولا نازلة من تحت.
                    • الأصابع مقوّسة كأنك ماسك كرة صغيرة، والدوس بطرف الإصبع مش ببطنه.
                    • الكتف والكوع مرتاحين تمامًا: أي شدّ هيتحوّل لبطء ووجع بعدين.

                    القاعدة الذهبية: لو حسيت بوجع أو شدّ، وقّف وريّح. العزف الصح مريح.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p0-2", title: "أرقام الأصابع",
                    body: """
                    كل دروس البيانو بتتكلم بلغة أرقام الأصابع — احفظها من دلوقتي:

                    • الإبهام = ١
                    • السبابة = ٢
                    • الوسطى = ٣
                    • البنصر = ٤
                    • الخنصر = ٥

                    الترقيم واحد في اليدين: إبهام اليمين ١ وإبهام الشمال ١. لما درس يقولك «الإصبع ٣» يبقى الوسطى في اليد اللي الدرس شغّال بيها.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p0-3", title: "لاقي كل نغمات C على البيانو",
                    body: """
                    أسرع طريقة تحفظ بيها خريطة البيانو: المفاتيح السوداء بتتكرر في مجموعات (اتنين، تلاتة، اتنين، تلاتة...). النغمة اللي قبل مجموعة الاتنين السود على طول هي C.

                    اللعبة: دوس على كل C موجودة على الكيبورد اللي تحت (اتنين). لو دوست صح هتتلوّن أخضر، ولو غلطت هتتحسب عليك غلطة بس كمّل.
                    """,
                    kind: .findNotes(pitchClass: 0, name: "C")),
                PianoLesson(
                    id: "p0-4", title: "لاقي كل نغمات F على البيانو",
                    body: """
                    النغمة اللي قبل مجموعة التلاتة السود مباشرة هي F. لاقي التلات نسخ بتوعها على الكيبورد ودوس عليهم.
                    """,
                    kind: .findNotes(pitchClass: 5, name: "F")),
                PianoLesson(
                    id: "p0-5", title: "أول خمس نغمات — اليد اليمين",
                    body: """
                    حط إبهام اليمين (١) على C وخلي كل إصبع على المفتاح اللي بعده: ١ على C، ٢ على D، ٣ على E، ٤ على F، ٥ على G. دي «وضعية الخمس نغمات» وأشهر بداية في العالم.

                    الكيبورد هيضيء النغمة المطلوبة بالأخضر — دوس عليها بالإصبع المكتوب فوقها. طالع ونازل على مهلك، الدقة قبل السرعة.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 65, 64, 62, 60],
                                  fingers: [1, 2, 3, 4, 5, 4, 3, 2, 1])),
                PianoLesson(
                    id: "p0-6", title: "أول خمس نغمات — اليد الشمال",
                    body: """
                    نفس الوضعية باليد الشمال: الخنصر (٥) على C والإبهام (١) على G. الشمال بتبدأ بالخنصر وبتطلع بالإبهام.

                    درّب كل يد لوحدها الأول — دمج اليدين مرحلة جاية.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 65, 64, 62, 60],
                                  fingers: [5, 4, 3, 2, 1, 2, 3, 4, 5])),
            ]),
        PianoStage(
            id: "p1", title: "المرحلة ١: السلالم الأساسية",
            subtitle: "سلالم غربية بأوكتاف واحد — أساس أي عازف",
            lessons: [
                PianoLesson(
                    id: "p1-1", title: "سلّم C الكبير — يد يمين",
                    body: """
                    أشهر سلّم في العالم: كله مفاتيح بيضاء. سرّه في «عدّي الإبهام»: بتلعب ١ ٢ ٣ وبعدين الإبهام بيعدّي تحت الوسطى عشان يكمل ١ ٢ ٣ ٤ ٥.

                    اسمعه الأول من زرار «اسمع التسلسل»، وبعدين العبه ورا الإضاءة الخضراء وركّز على أرقام الأصابع.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 69, 71, 72, 71, 69, 67, 65, 64, 62, 60],
                                  fingers: [1, 2, 3, 1, 2, 3, 4, 5, 4, 3, 2, 1, 3, 2, 1])),
                PianoLesson(
                    id: "p1-2", title: "سلّم G الكبير — أول دييز",
                    body: """
                    سلّم G زيه زي C بالظبط ما عدا نغمة واحدة: F بقت F# (المفتاح الأسود). نفس أرقام الأصابع ونفس عدّي الإبهام.

                    لاحظ: تغيير نغمة واحدة من السلّم بينقله لبيت جديد تمامًا.
                    """,
                    kind: .guided(notes: [67, 69, 71, 72, 74, 76, 78, 79, 78, 76, 74, 72, 71, 69, 67],
                                  fingers: [1, 2, 3, 1, 2, 3, 4, 5, 4, 3, 2, 1, 3, 2, 1])),
                PianoLesson(
                    id: "p1-3", title: "سلّم F الكبير — أول بيمول",
                    body: """
                    سلّم F فيه Bb بدل B. وأصابعه مختلفة شوية: الصعود ١ ٢ ٣ ٤ وبعدين الإبهام، عشان البيمول بيتلعب بالإصبع ٤.

                    درّبه بطيء لحد ما الإبهام يعدّي بسلاسة من غير ما إيدك تتحرك.
                    """,
                    kind: .guided(notes: [65, 67, 69, 70, 72, 74, 76, 77, 76, 74, 72, 70, 69, 67, 65],
                                  fingers: [1, 2, 3, 4, 1, 2, 3, 4, 3, 2, 1, 4, 3, 2, 1])),
                PianoLesson(
                    id: "p1-4", title: "سلّم A الصغير الطبيعي",
                    body: """
                    السلالم الصغيرة إحساسها حزين وهادي. A الصغير كله أبيض برضه (هو «القريب» بتاع C الكبير — نفس النغمات وبداية مختلفة!). أصابعه زي C الكبير.

                    قارن إحساسه بإحساس C الكبير: نفس المفاتيح، بيت مختلف، مزاج مختلف تمامًا.
                    """,
                    kind: .guided(notes: [69, 71, 72, 74, 76, 77, 79, 81, 79, 77, 76, 74, 72, 71, 69],
                                  fingers: [1, 2, 3, 1, 2, 3, 4, 5, 4, 3, 2, 1, 3, 2, 1])),
                PianoLesson(
                    id: "p1-5", title: "سلّم D الصغير الطبيعي",
                    body: """
                    D الصغير فيه Bb واحدة. هو السلّم القريب من مقام البياتي في النغمات (من غير ربع التون) — هتقابله تاني في مصاحبات المقامات.
                    """,
                    kind: .guided(notes: [62, 64, 65, 67, 69, 70, 72, 74, 72, 70, 69, 67, 65, 64, 62],
                                  fingers: [1, 2, 3, 1, 2, 3, 4, 5, 4, 3, 2, 1, 3, 2, 1])),
                PianoLesson(
                    id: "p1-6", title: "سلّم C الكبير — أوكتافان",
                    body: """
                    خطوة المحترفين الأولى: نفس السلّم بس على أوكتافين. الإبهام بيعدّي مرتين في الصعود. بطيء جدًا الأول، والسرعة هتيجي لوحدها مع التكرار اليومي.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77, 79, 81, 83, 84,
                                          83, 81, 79, 77, 76, 74, 72, 71, 69, 67, 65, 64, 62, 60],
                                  fingers: [1, 2, 3, 1, 2, 3, 4, 1, 2, 3, 1, 2, 3, 4, 5,
                                            4, 3, 2, 1, 3, 2, 1, 4, 3, 2, 1, 3, 2, 1])),
            ]),
        PianoStage(
            id: "p2", title: "المرحلة ٢: سلالم المقامات على البيانو",
            subtitle: "المقامات التسعة — بتوناتها المضبوطة هنا، وبمصاحباتها على البيانو الحقيقي",
            lessons: [
                PianoLesson(
                    id: "p2-1", title: "حقيقة أرباع التون على البيانو",
                    body: """
                    لازم تعرف الحقيقة دي من الأول: البيانو الحقيقي متقسّم ١٢ نصف تون بس في الأوكتاف، فمفيهوش ربع تون خالص.

                    • المقامات اللي من غير أرباع تون (نهاوند، كرد، عجم، حجاز، حجاز كار) بتتلعب على البيانو زي ما هي.
                    • المقامات اللي فيها أرباع تون (راست، بياتي، صبا، سيكاه) بتتلعب على الأورج والكيبوردات المبرمجة، أو على البيانو بأقرب نغمة عادية مع مصاحبة مناسبة.

                    هنا في الأب، بيانو المقام في «عزف حر» بيعزف أرباع التون بتونها المضبوط بالسنت عشان ودنك تحفظها صح — والتدريب الصوتي الحقيقي عليها مكانه المدرب اللايف بصوتك.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p2-rast", title: "مقام الراست — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام الراست: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "rast")),
                PianoLesson(
                    id: "p2-bayati", title: "مقام البياتي — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام البياتي: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "bayati")),
                PianoLesson(
                    id: "p2-hijaz", title: "مقام الحجاز — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام الحجاز: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "hijaz")),
                PianoLesson(
                    id: "p2-nahawand", title: "مقام النهاوند — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام النهاوند: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "nahawand")),
                PianoLesson(
                    id: "p2-kurd", title: "مقام الكرد — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام الكرد: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "kurd")),
                PianoLesson(
                    id: "p2-saba", title: "مقام الصبا — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام الصبا: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "saba")),
                PianoLesson(
                    id: "p2-sikah", title: "مقام السيكاه — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام السيكاه: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "sikah")),
                PianoLesson(
                    id: "p2-ajam", title: "مقام العجم — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام العجم: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "ajam")),
                PianoLesson(
                    id: "p2-hijazkar", title: "مقام الحجاز كار — افتح صفحته واتدرب",
                    body: "افتح صفحة مقام الحجاز كار: اسمع المعلّم بيغنّي السلّم، وشوف درجاته على بيانو المقام هناك، وارجع هنا علّمه كمكتمل.",
                    kind: .maqamJump(maqamID: "hijazkar")),
            ]),
        PianoStage(
            id: "p3", title: "المرحلة ٣: الكوردات",
            subtitle: "من كورد واحد لأشهر التتابعات ومصاحبات المقامات",
            lessons: [
                PianoLesson(
                    id: "p3-1", title: "كورد C الكبير — أول كورد",
                    body: """
                    الكورد بيتبني من درجات ١ و٣ و٥ في السلّم. في C: النغمات C وE وG. حط الإصبع ١ على C و٣ على E و٥ على G واضربهم مع بعض.

                    جرّب الزرارين: «اسمع الكورد» (النغمات مع بعض) و«اسمعه مفكك» (واحدة ورا التانية — وده اسمه أرابيج).

                    امتى بنستخدمه: الكورد الكبير هو «البيت» — كورد الراحة اللي الأغنية بتبدأ منه وبترجعله، وهدفه الإحساس بالاستقرار والبهجة.
                    """,
                    kind: .chord(notes: [60, 64, 67])),
                PianoLesson(
                    id: "p3-2", title: "كورد A الصغير",
                    body: """
                    الكورد الصغير بيتبني بنفس الطريقة من السلّم الصغير: A وC وE. لاحظ إحساسه أهدى وأحزن من C الكبير، مع إن الفرق الحقيقي في البناء نصف تون في النغمة الوسطانية.

                    امتى بنستخدمه: هو بيت الأغاني الحزينة والهادية — أي أغنية في مقام صغير (زي النهاوند) بتبدأ منه وبترجعله.
                    """,
                    kind: .chord(notes: [69, 72, 76])),
                PianoLesson(
                    id: "p3-3", title: "كوردا F وG — رفقاء C الدائمين",
                    body: """
                    في أي سلّم، أهم ٣ كوردات هي اللي بتتبني على الدرجات ١ و٤ و٥ — وبتتسّمى بأرقام رومانية I وIV وV. في سلّم C: الكوردات C وF وG، وبأي ترتيب فيهم تقدر تصاحب أغاني كاملة.

                    الدرس ده فيه F (F وA وC)، وكورد G في الدرس اللي بعده ضمن التتابع.

                    امتى بنستخدمهم: F هو كورد «الخروج» — بيوسّع الأغنية ويديها نَفَس، وG هو كورد «الشدّ» — بيعلّق السمع وبيطلب الرجوع للبيت C. التلاتة مع بعض بيصاحبوا أغاني كاملة.
                    """,
                    kind: .chord(notes: [65, 69, 72])),
                PianoLesson(
                    id: "p3-4", title: "انقلابات الكورد",
                    body: """
                    نفس نغمات الكورد بس بترتيب مختلف: مرة C تحت، ومرة E تحت، ومرة G تحت. الكورد هو هو واسمه هو هو، بس «الشكل» اتغيّر — وده اللي بيخلي الانتقال بين الكوردات ناعم بدل القفزات.

                    جرّب الأشكال التلاتة واسمع إن الإحساس واحد تقريبًا.

                    امتى بنستخدمهم: الانقلاب هدفه الحركة الناعمة — تختار الشكل اللي نغماته أقرب لليدك من الكورد اللي قبله، فالمصاحبة تمشي من غير قفزات.
                    """,
                    kind: .chordVariants([[60, 64, 67], [64, 67, 72], [67, 72, 76]])),
                PianoLesson(
                    id: "p3-5", title: "أشهر تتابع كوردات في العالم",
                    body: """
                    C ثم Am ثم F ثم G — التتابع ده ورا مئات الأغاني المشهورة عربي وأجنبي. دوس على كل كورد واسمعه، وبعدين «اسمع الكل ورا بعض» وحسّ إزاي كل كورد بيسلّمك للي بعده وآخرهم بيرجعك للأول.
                    """,
                    kind: .progression([("C", [60, 64, 67]), ("Am", [69, 72, 76]),
                                        ("F", [65, 69, 72]), ("G", [67, 71, 74])])),
                PianoLesson(
                    id: "p3-6", title: "مصاحبة الراست على البيانو",
                    body: """
                    على البيانو والأورج، مصاحبة الراست الشائعة: C وF وG. اللحن بيغنّي درجات الراست بأرباع تونها (على آلة مبرمجة)، والمصاحبة تحتُه بالكوردات دي.

                    جرّب التتابع واسمع إحساس «البيت» لما بترجع لـ C.
                    """,
                    kind: .progression([("C", [60, 64, 67]), ("F", [65, 69, 72]),
                                        ("G", [67, 71, 74]), ("C", [60, 64, 67])])),
                PianoLesson(
                    id: "p3-7", title: "مصاحبة النهاوند على البيانو",
                    body: """
                    النهاوند قريب من المينور، ومصاحبته الشائعة: Cm وFm وG. لاحظ إن كورد G «كبير» رغم إن المقام حزين — هو ده اللي بيدّي دفعة الرجوع للبيت في القفلة.
                    """,
                    kind: .progression([("Cm", [60, 63, 67]), ("Fm", [65, 68, 72]),
                                        ("G", [67, 71, 74]), ("Cm", [60, 63, 67])])),
                PianoLesson(
                    id: "p3-8", title: "مصاحبة البياتي على البيانو",
                    body: """
                    البياتي بيتصاحب عادة بـ Dm وGm وA. وكورد الحجاز الشائع: D وEb وCm — البيمول اللي جنب الركوز هو علامة الحجاز المميزة حتى في المصاحبة. التتابع اللي تحت بتاع البياتي، وجرّب تدوّر على كوردات الحجاز دي في «عزف حر»: D ‏(D F# A) وEb ‏(Eb G Bb) وCm ‏(C Eb G).
                    """,
                    kind: .progression([("Dm", [62, 65, 69]), ("Gm", [67, 70, 74]),
                                        ("A", [69, 73, 76]), ("Dm", [62, 65, 69])])),
                PianoLesson(
                    id: "p3-9", title: "قاموس الكوردات — كل الكوردات من أي جذر",
                    body: """
                    هنا كل الكوردات الشائعة الاستخدام في مكان واحد: ١٦ نوع كورد (كبير، صغير، سبعات بأنواعها، معلّق، منقوص، مزاد، سادس، مضاف التاسعة...) × ١٢ جذرًا = ١٩٢ كوردًا.

                    ومرتبين زي ما هتلاقيهم تحت: بالجذر — كل كوردات الـ A تحت بعض (الكبير والصغير والسبعة والخمسة وكل الأنواع)، وبعدين الـ B بنفس الطريقة، وهكذا لحد ما تخلص النغمات كلها. دوس على أي كورد يفتح صفحته لوحده: شكله على الكيبورد، ونغماته، وامتى بنستخدمه، واسمعه كامل ومفكك، واتأكد منه بالمايك على بيانوك.
                    """,
                    kind: .chordExplorer),
            ]),
        PianoStage(
            id: "p4", title: "المرحلة ٤: تمارين الأصابع واليدين",
            subtitle: "القوة والاستقلال والسرعة — شغل يومي قصير",
            lessons: [
                PianoLesson(
                    id: "p4-1", title: "تمرين هانون رقم ١ (الجزء الأول)",
                    body: """
                    شارل هانون كتب أشهر تمارين أصابع في تاريخ البيانو (١٨٧٣). التمرين الأول نمط ٥ نغمات طالع بيتكرر وبيتحرك درجة درجة، وبيرجع نازل بأنماط معكوسة.

                    العبه بطيء جدًا وبقوة متساوية من كل إصبع — الهدف إن الخنصر يبقى بقوة الإبهام. ده تمرينك اليومي الدائم.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 65, 64, 62,
                                          62, 64, 65, 67, 69, 67, 65, 64,
                                          64, 65, 67, 69, 71, 69, 67, 65,
                                          65, 67, 69, 71, 72, 71, 69, 67,
                                          65, 64, 62, 60, 59, 60, 62, 64,
                                          64, 62, 60, 59, 57, 59, 60, 62,
                                          62, 60, 59, 57, 55, 57, 59, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p4-2", title: "تمرين استقلال الأصابع",
                    body: """
                    حط إبهام اليمين على C و«اثبته» عليها في خيالك طول التمرين (في البيانو الحقيقي هتفضل دايس عليها فعلًا)، والعب النغمات المضيئة بالأصابع ٣ و٤ و٥ بس.

                    التمرين ده بيبني أهم مهارة عند العازف: كل إصبع يشتغل لوحده من غير ما باقي الإيد تتحرك.
                    """,
                    kind: .guided(notes: [64, 67, 64, 67, 65, 67, 65, 67],
                                  fingers: [3, 5, 3, 5, 4, 5, 4, 5])),
                PianoLesson(
                    id: "p4-3", title: "تمرين تبادل اليدين",
                    body: """
                    العب سلّم C الكبير ده بتبادل اليدين: نغمة باليمين، نغمة بالشمال، نغمة باليمين... وهكذا طالع ونازل.

                    على الكيبورد اللي تحت دوس بإصبعك عادي — التمرين الحقيقي في «تخيّل» اليدين وتنظيمهم، وعلى البيانو الحقيقي هتحس إن إيدك الشمال بتتعلم تتحرك بثقة زي اليمين.
                    """,
                    kind: .guided(notes: [60, 62, 64, 65, 67, 69, 71, 72, 71, 69, 67, 65, 64, 62, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p4-4", title: "السلّم الكروماتيكي — كل النغمات",
                    body: """
                    الكروماتيكي يعني كل أنصاف التون ورا بعض: أبيض أسود أبيض أسود... هو تمرين سرعة ودقة ممتاز، وبيعرّفك على خريطة البيانو كلها في دقيقة.

                    طالع من C لحد C اللي فوق وارجع.
                    """,
                    kind: .guided(notes: [60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72,
                                          71, 70, 69, 68, 67, 66, 65, 64, 63, 62, 61, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p4-5", title: "إزاي تتمرّن صح — قواعد السرعة",
                    body: """
                    • السرعة بنت الدقة: العب بطيء لحد ما التسلسل يبقى صح ٣ مرات ورا بعض، بعدين زوّد السرعة شوية.
                    • ٥ دقايق تمارين أصابع يوميًا أحسن من ساعة مرة في الأسبوع.
                    • لو إصبع بيغلط في نفس الحتة كل مرة، دي مش غلطة عشوائية — دي «حتة ضعيفة» تتلعب لوحدها ١٠ مرات.
                    • سجّل نفسك وانت بتعزف كل أسبوع: ودنك هتلقط تقدم مش هتحس بيه وانت بتعزف.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "p5", title: "المرحلة ٥: العزف المنفرد (السولو)",
            subtitle: "ألحان كاملة — من أول لحن لحد اللحن بالمصاحبة",
            lessons: [
                PianoLesson(
                    id: "p5-1", title: "نشيد الفرح — بيتهوفن",
                    body: """
                    أول لحن كامل لأي عازف في العالم، من السيمفونية التاسعة لبيتهوفن. كله في وضعية C والأصابع مكتوبة فوق كل نغمة.

                    اسمعه الأول، وبعدين العبه ورا الإضاءة، وبعدين جرّب تعزفه من غير ما تبص على الإضاءة — كده بدأت «تعزف» فعلًا.
                    """,
                    kind: .guided(notes: [64, 64, 65, 67, 67, 65, 64, 62, 60, 60, 62, 64, 64, 62, 62],
                                  fingers: [3, 3, 4, 5, 5, 4, 3, 2, 1, 1, 2, 3, 3, 2, 2])),
                PianoLesson(
                    id: "p5-2", title: "Twinkle Twinkle — لحن فرنسي تقليدي",
                    body: """
                    اللحن الفرنسي الشهير اللي موتسارت عمل عليه تنويعات وهو صغير. أطول شوية وبيطلع لحد A — لاحظ إن إيدك هتتمدّ بره وضعية الخمس نغمات وترجع.
                    """,
                    kind: .guided(notes: [60, 60, 67, 67, 69, 69, 67, 65, 65, 64, 64, 62, 62, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p5-3", title: "لحن تدريبي على النهاوند",
                    body: """
                    لحن قصير متألف للتدريب على درجات النهاوند بالنغمات العادية (C D Eb F G Ab B). الجملة الأولى بتطلع للجواب، والتانية بتقفل على الركوز C.

                    وانت بتعزفه، حسّ بالسفر والرجوع للبيت — ده «سير» المقام اللي درسته في الأساسيات.
                    """,
                    kind: .guided(notes: [60, 62, 63, 65, 67, 65, 63, 62, 60,
                                          67, 68, 71, 72, 71, 68, 67, 65, 63, 62, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p5-4", title: "من يد واحدة ليدين — إضافة المصاحبة",
                    body: """
                    خطوة السولو الحقيقية: اليمين بتعزف اللحن، والشمال بتدوس كورد واحد في أول كل جملة.

                    خطة نشيد الفرح بالمصاحبة:
                    • الجملة الأولى (E E F G...): كورد C بالشمال.
                    • الجملة اللي فيها صعود ووقوف: كورد F وبعدين G.
                    • القفلة الأخيرة: ارجع لـ C.

                    جرّبها على مهلك: لحن باليمين هنا في الدرس اللي فات، وكورد واحد بالشمال كل جملة. التنسيق بين اليدين بييجي بالممارسة البطيئة، مش بالموهبة.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "p6", title: "المرحلة ٦: للاحتراف",
            subtitle: "النقل، ومصاحبة المغنّي، والارتجال، وخطة المحترف اليومية",
            lessons: [
                PianoLesson(
                    id: "p6-1", title: "النقل (Transposition) — نفس اللحن من G",
                    body: """
                    المحترف يقدر يعزف أي لحن من أي نغمة بداية — مهارة أساسية عشان تناسب طبقة صوت أي مغنّي.

                    ده نشيد الفرح نفسه بس منقول لسلّم G (أعلى ٧ أنصاف تون). لاحظ: شكل اللحن وأبعاده هو هو، والبيت بس اللي اتغيّر. أصابعك هتلعب نفس الأرقام لو حطيت إيدك في وضعية G.
                    """,
                    kind: .guided(notes: [71, 71, 72, 74, 74, 72, 71, 69, 67, 67, 69, 71, 71, 69, 69],
                                  fingers: [3, 3, 4, 5, 5, 4, 3, 2, 1, 1, 2, 3, 3, 2, 2])),
                PianoLesson(
                    id: "p6-2", title: "مصاحبة مغنّي — قواعد ذهبية",
                    body: """
                    لما تصاحب مغنّي، دورك خدمة الصوت مش منافسته:

                    • الكوردات تحت الجمل الغنائية، وخفّف أو اسكت والمغنّي في عزّ الجملة.
                    • املأ الفراغات بين الجمل بلمسات قصيرة (اسمها «ردود»).
                    • طبقة المصاحبة أنسب لما تكون تحت طبقة المغنّي مش فوقها.
                    • لو المغنّي نقل مقام، امشِ وراه فورًا — المصاحب الشاطر ودنُه قبل إيده.

                    تتابعات مصاحبات المقامات في مرحلة الكوردات هي عدّتك الأساسية — احفظها زي اسمك.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p6-3", title: "التقاسيم والارتجال على البيانو",
                    body: """
                    التقاسيم هي ارتجال حر على المقام: بتبدأ من الركوز، تطلع درجة درجة وانت «بتعرّف» ودن السامع بالمقام، تزور الجنس الفرع، وتقفل برجوع هادي للركوز.

                    وصفة بداية عملية:
                    • العب درجات المقام صعودًا ببطء وسيب فراغات.
                    • اقف وقفات قصيرة على الدرجات القوية (الركوز والخامسة).
                    • كرّر أي جملة عجبتك مرتين — التكرار في التقاسيم قوة مش ضعف.
                    • اختم دايمًا على الركوز.

                    جرّبها في «عزف حر» على بيانو أي مقام، وسجّل نفسك.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p6-4", title: "خطة المحترف اليومية — ٢٠ دقيقة",
                    body: """
                    • ٥ دقايق: تمارين أصابع (هانون ١ + كروماتيكي).
                    • ٥ دقايق: سلّم اليوم (سلّم واحد بأوكتافين، يدين مع بعض بالتدريج).
                    • ٥ دقايق: كوردات وتتابع واحد من مصاحبات المقامات لحد ما يبقى تلقائي.
                    • ٥ دقايق: لحن شغّال عليه + دقيقة ارتجال حر على مقام اليوم.

                    واربطها بتمرينك الصوتي: نفس مقام اليوم في البيانو هو مقام المدرب اللايف — كده البيانو والصوت بيبنوا نفس الخريطة في مخك.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "p7", title: "المرحلة ٧: قراءة النوتة الموسيقية",
            subtitle: "المدرّج، والمفاتيح، وقيم النغمات — تقرأ المزيكا بعينك",
            lessons: [
                PianoLesson(
                    id: "p7-1", title: "المدرّج ومفتاح صول",
                    body: """
                    النوتة بتتكتب على «مدرّج»: ٥ خطوط أفقية، وكل ما النغمة طلعت على المدرّج بقت أحدّ. الخطوط والمسافات بينها أماكن للنغمات بالترتيب.

                    المدرّج اللي هتقراه هنا عليه «مفتاح صول» (Treble) وهو مفتاح اليد اليمين والأصوات الحادة. خطوطه من تحت لفوق: E G B D F، والمسافات بينها: F A C E.

                    القاعدة العملية: النغمة اللي على الخط التاني من تحت هي G، واللي تحت المدرّج بخط صغير لوحدها هي C الوسطى. الدرس التطبيقي بعد درس القيم.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p7-2", title: "قيم النغمات والميزان",
                    body: """
                    شكل النغمة على الورق بيقولك هتعيش قد إيه:

                    • المستديرة (دايرة فاضية من غير ساق): ٤ ضربات.
                    • البيضاء (دايرة فاضية بساق): ضربتين.
                    • السوداء (دايرة مليانة بساق): ضربة واحدة.
                    • ذات السن (سوداء بساق وعلَم): نصف ضربة — اتنين منها بضربة.

                    و«الميزان» رقمين في أول المدرّج زي ٤/٤: يعني كل مازورة فيها ٤ ضربات سوداء. وانت بتعزف من النوتة، عدّ الضربات في راسك طول الوقت: ١ ٢ ٣ ٤، ١ ٢ ٣ ٤.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p7-3", title: "اقرأ والعب — درجات C على المدرّج",
                    body: """
                    النغمة هتظهر لك على المدرّج، وانت دوس عليها على الكيبورد. مفيش إضاءة المرة دي — عينك هي اللي بتقرأ.

                    ده سلّم C الكبير صعود وهبوط، بالنوتة بس.
                    """,
                    kind: .staffRead(notes: [60, 62, 64, 65, 67, 69, 71, 72,
                                              71, 69, 67, 65, 64, 62, 60])),
                PianoLesson(
                    id: "p7-4", title: "اقرأ والعب — نشيد الفرح بالنوتة",
                    body: """
                    نفس اللحن اللي عزفته في مرحلة السولو، بس المرة دي من النوتة الموسيقية مباشرة. لو وقفت في نغمة، زرار «اسمع اللحن» هيساعدك.
                    """,
                    kind: .staffRead(notes: [64, 64, 65, 67, 67, 65, 64, 62,
                                              60, 60, 62, 64, 64, 62, 62])),
                PianoLesson(
                    id: "p7-5", title: "اختبر نفسك — ١٠ نغمات عشوائية",
                    body: """
                    ١٠ نغمات هتظهر على المدرّج واحدة واحدة بترتيب عشوائي. دوس النغمة الصح على الكيبورد واجمع أعلى نتيجة تقدر عليها.
                    """,
                    kind: .staffQuiz),
                PianoLesson(
                    id: "p7-6", title: "مفتاح فا — مدرّج اليد الشمال",
                    body: """
                    اليد الشمال بتقرأ من مدرّج تاني عليه «مفتاح فا» (Bass)، وخطوطه من تحت لفوق: G B D F A. النغمات اللي تحت C الوسطى بتعيش هناك.

                    عازف البيانو بيقرأ المدرّجين مع بعض في نفس اللحظة — ودي مهارة بتيجي بالتدريج: الأول كل مدرّج لوحده (زي ما اتدربت على كل يد لوحدها)، وبعدين سطر من هنا وسطر من هنا.

                    في الأب ده التدريب العملي على مفتاح صول، ومفتاح فا هتلاقيه مشروحًا هنا عشان لما تقابل نوتة حقيقية تبقى عارف بتبص على إيه.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "p8", title: "المرحلة ٨: سلالم متقدمة وأرابيج",
            subtitle: "السلالم الاثنا عشر كلها، والهارموني والميلودي، والكوردات المفككة",
            lessons: [
                PianoLesson(
                    id: "p8-1", title: "مستكشف السلالم — ١٢ جذرًا × ٤ أنواع",
                    body: """
                    اختر أي نغمة بداية (الجذر) وأي نوع سلّم — كبير، أو صغير طبيعي، أو صغير هارموني، أو صغير ميلودي — والكيبورد هيضيء لك الطريق نغمة نغمة.

                    الفكرة اللي لازم تخرج بيها: «شكل» السلّم (ترتيب الأبعاد) ثابت، والجذر بس بيحرّكه. اللي بيظبط على C بيظبط على أي جذر بنفس الأصابع تقريبًا.
                    """,
                    kind: .scaleExplorer),
                PianoLesson(
                    id: "p8-2", title: "سلّم A الصغير الهارموني",
                    body: """
                    الهارموني = الصغير الطبيعي بس سابعته مرفوعة نصف تون (G# بدل G). الرفعة دي بتخلق كورد خامس قوي بيشدّك للبيت — وهو سرّ إحساس «الشرقي» في ألحان غربية كتير، وقريب جدًا من روح الحجاز.

                    لاحظ البعد الكبير بين الدرجة السادسة والسابعة وانت طالع.
                    """,
                    kind: .guided(notes: [57, 59, 60, 62, 64, 65, 68, 69,
                                          68, 65, 64, 62, 60, 59, 57],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-3", title: "سلّم D الصغير الهارموني",
                    body: """
                    نفس الشكل من D: السابعة C# مرفوعة. ده سلّم هتلاقيه في ألحان شرقية وغربية كتير جدًا.
                    """,
                    kind: .guided(notes: [62, 64, 65, 67, 69, 70, 73, 74,
                                          73, 70, 69, 67, 65, 64, 62],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-4", title: "سلّم A الصغير الميلودي",
                    body: """
                    الميلودي حيلة ذكية: وانت طالع بترفع السادسة والسابعة (F# وG#) عشان الصعود يبقى سلس، وانت نازل بترجع للصغير الطبيعي (F وG عاديين).

                    عشان كده التسلسل اللي تحت مش متماثل: الصعود غير الهبوط. دي مش غلطة — ده هو الميلودي.
                    """,
                    kind: .guided(notes: [57, 59, 60, 62, 64, 66, 68, 69,
                                          67, 65, 64, 62, 60, 59, 57],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-5", title: "أرابيج كورد C — أوكتاف واحد",
                    body: """
                    الأرابيج هو الكورد متعزف مفكك: نغماته واحدة ورا التانية بدل مع بعض. الأرابيجات هي عضلة العازف اليومية زي السلالم بالظبط، وهي كمان أساس مصاحبات كاملة (الكورد المفكك تحت اللحن).

                    أصابع اليمين المشهورة للأرابيج: ١ ٢ ٣ ٥ طالع، و٥ ٣ ٢ ١ نازل.
                    """,
                    kind: .guided(notes: [60, 64, 67, 72, 67, 64, 60],
                                  fingers: [1, 2, 3, 5, 3, 2, 1])),
                PianoLesson(
                    id: "p8-6", title: "أرابيج كورد F — أوكتافان",
                    body: """
                    نفس الفكرة على أوكتافين كاملين من F اللي تحت. خلي كل نغمة بنفس القوة، وخصوصًا اللي بالإبهام.
                    """,
                    kind: .guided(notes: [53, 57, 60, 65, 69, 72, 77,
                                          72, 69, 65, 60, 57, 53],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-7", title: "أرابيج كورد A الصغير",
                    body: "A وC وE طالع لحد الجواب وراجع. الأرابيجات الصغيرة هتلاقيها في مصاحبات النهاوند والبياتي طول الوقت.",
                    kind: .guided(notes: [57, 60, 64, 69, 64, 60, 57],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-8", title: "أرابيج كورد D الصغير",
                    body: "D وF وA طالع وراجع. درّب الأرابيجات الأربعة (C وF وAm وDm) ورا بعض كل يوم واعتبرهم تسخينك.",
                    kind: .guided(notes: [62, 65, 69, 74, 69, 65, 62],
                                  fingers: nil)),
                PianoLesson(
                    id: "p8-9", title: "اليدان معًا والحركة العكسية",
                    body: """
                    آخر مهارة سلالم: اليدان معًا. ابدأ بـ «الحركة العكسية»: اليدان بيبدأوا من نفس النغمة وبيتحركوا عكس بعض (يمين طالعة وشمال نازلة بنفس الدرجات) — لأنهم مراية بعض، دي أسهل طريقة تدخل بيها اليدين معًا.

                    وبعدها «الحركة المتوازية»: نفس الاتجاه، وهنا الشمال بتلعب نفس أرقام أصابع اليمين بالمراية.

                    على بيانو حقيقي: العب سلّم C بيد واحدة لحد الإتقان، وبعدين عكسي، وبعدين متوازي بسرعة بطيئة جدًا. هنا في الكيبورد، العب خط اليمين من درس سلّم C بأوكتافين وتخيّل الشمال بتعمل مرايته.
                    """,
                    kind: .info),
            ]),
        PianoStage(
            id: "p9", title: "المرحلة ٩: كوردات متقدمة وإيقاع وتدريب سمعي",
            subtitle: "السبعات، والمترونوم، وودنك تتعرف على النغمات",
            lessons: [
                PianoLesson(
                    id: "p9-1", title: "كورد السابعة المسيطرة — C7",
                    body: """
                    زوّد على أي كورد كبير نغمة رابعة: الدرجة السابعة المنخفضة. C7 = ‏C E G Bb.

                    الكورد ده «متوتر» ومش مستقر — بيطلب يتحلّ على كورد البيت اللي بعده (F في حالة C7). التوتر والحل ده هو محرك القفلات في أغلب المزيكا.

                    امتى بنستخدمه: قبل القفلات والرجوع للبيت — وهو قلب البلوز، وأي مرة عايز «تشدّ» السمع للكورد اللي جاي.
                    """,
                    kind: .chord(notes: [60, 64, 67, 70])),
                PianoLesson(
                    id: "p9-2", title: "السابعة الكبيرة والصغيرة — Cmaj7 وCm7",
                    body: """
                    • السابعة الكبيرة (maj7): سابعة طبيعية — إحساس ناعم وحالم، بتاع الجاز والبوب الهادي.
                    • السابعة الصغيرة (m7): كورد صغير + سابعة منخفضة — دافية ومستقرة نسبيًا.

                    جرّب الشكلين وقارن: الاتنين ٤ نغمات، والفرق في نغمتين بس.

                    امتى بنستخدمهم: maj7 لما عايز كورد البيت يبقى حالم وفخم (جاز وبوب هادي)، وm7 لما عايز الصغير يبقى ناعم ومرن (فانك وسول) — والاتنين أساس تتابعات الجاز.
                    """,
                    kind: .chordVariants([[60, 64, 67, 71], [60, 63, 67, 70]])),
                PianoLesson(
                    id: "p9-3", title: "المعلّق والمنقوص والمزاد",
                    body: """
                    ٣ أشكال لازم ودنك تعرفهم:
                    • المعلّق (sus4): النغمة الوسطانية متشالة ومحطوط مكانها الرابعة — معلّق ومستني يتحل.
                    • المنقوص (dim): نغمتين وسطانيين منخفضين — توتر وقلق، بتاع مشاهد الرعب والانتقالات.
                    • المزاد (aug): الخامسة مرفوعة — إحساس «حلم» غريب.

                    جرّب الأشكال التلاتة.

                    امتى بنستخدمهم: sus4 للتعليق قبل الحل في نهاية الجمل، وdim كعبور سريع متوتر بين كوردين (مش بيقعد عليه)، وaug كعبور حالم بيشد للكورد اللي بعده.
                    """,
                    kind: .chordVariants([[60, 65, 67], [60, 63, 66], [60, 64, 68]])),
                PianoLesson(
                    id: "p9-4", title: "تتابع ii–V–I — عمود الجاز والبوب",
                    body: """
                    Dm7 ثم G7 ثم Cmaj7: أشهر تتابع في الجاز وموجود في بوب كتير. سرّه إن كل كورد بيحلّ على اللي بعده بسلاسة (نغمات مشتركة وقيادة صوتية قريبة).

                    اسمعه كله ورا بعض وحسّ بـ «الرجوع للبيت» عند آخر كورد.

                    امتى بنستخدمه: ده التتابع اللي بتبني عليه قفلات الجاز والبوب — ii بيجهّز، وV7 بيشدّ، وI بيحلّ في البيت.
                    """,
                    kind: .progression([("Dm7", [62, 65, 69, 72]), ("G7", [67, 71, 74, 77]),
                                        ("Cmaj7", [60, 64, 67, 71])])),
                PianoLesson(
                    id: "p9-5", title: "المترونوم — اتدرّب على الزمن",
                    body: """
                    المترونوم هو مدرب الإيقاع الصامت: نقرة منتظمة بسرعة بتختارها (BPM = عدد الضربات في الدقيقة)، وكل رابع نقرة أعلى (بداية مازورة ٤/٤).

                    القاعدة: ابدأ أي تمرين بسرعة تقدر تعزفه فيها من غير ولا غلطة (حتى لو ٥٠)، وزوّد ٥ درجات كل ما يثبت. شغّله واعزف معاه سلّم C من «عزف حر» أو أي تمرين أصابع.
                    """,
                    kind: .metronome),
                PianoLesson(
                    id: "p9-6", title: "تدريب سمعي — دي نغمة إيه؟",
                    body: """
                    ودنك هي آلتك الأولى. هتسمع نغمة من سلّم C الكبير، وانت تدوس على اللي تفتكرها هي على الكيبورد. ١٠ جولات — الهدف إن ودنك تربط الصوت بالمكان من غير ما تبص.
                    """,
                    kind: .earNotes),
                PianoLesson(
                    id: "p9-7", title: "العدّ أثناء العزف",
                    body: """
                    المحترفين بيعدّوا وهم بيعزفوا — بصوت واطي أو في راسهم: ١ ٢ ٣ ٤ لكل مازورة. وتقسيم الضربة: «١ و ٢ و ٣ و ٤ و» لما تعزف نغمتين في الضربة (ذوات السن).

                    تدريب عملي: شغّل المترونوم من الدرس اللي فات على ٦٠، وصقّف (أو دوس نغمة واحدة) على كل نقرة، وبعدين على «و» اللي بين النقرات. الإيقاع مهارة جسم قبل ما تكون مهارة ودن.
                    """,
                    kind: .info),
                PianoLesson(
                    id: "p9-8", title: "قاموس الكوردات — مرجع كامل",
                    body: "نفس قاموس مرحلة الكوردات، هنا كمرجع سريع: ١٦ نوعًا × ١٢ جذرًا. اختر أي كورد واسمعه وشوف نغماته.",
                    kind: .chordExplorer),
            ]),
        PianoStage(
            id: "p10", title: "ألحان إضافية — تكملة مرحلة السولو",
            subtitle: "٣ ألحان كمان: فرنسي، وإنجليزي، وشرقي على الحجاز",
            lessons: [
                PianoLesson(
                    id: "p10-1", title: "Frère Jacques — لحن فرنسي تقليدي",
                    body: """
                    لحن الأطفال الفرنسي الأشهر، وبيتعزف كمان كـ «قانون» (نفس اللحن بيبدأ من حتت مختلفة). نصّه الأول هنا: جمل قصيرة بتتكرر — لاحظ إزاي التكرار بيبني اللحن.
                    """,
                    kind: .guided(notes: [60, 62, 64, 60, 60, 62, 64, 60,
                                          64, 65, 67, 64, 65, 67],
                                  fingers: nil)),
                PianoLesson(
                    id: "p10-2", title: "Mary Had a Little Lamb",
                    body: """
                    لحن إنجليزي تقليدي بسيط ومبني كله تقريبًا على ٣ نغمات في الأول — مثال ممتاز إن اللحن الحلو مش محتاج نغمات كتير، محتاج ترتيب حلو.
                    """,
                    kind: .guided(notes: [64, 62, 60, 62, 64, 64, 64, 62, 62, 62,
                                          64, 67, 67, 64, 62, 60, 62, 64, 64, 64, 64,
                                          62, 62, 64, 62, 60],
                                  fingers: nil)),
                PianoLesson(
                    id: "p10-3", title: "لحن تدريبي على الحجاز",
                    body: """
                    لحن متألف للتدريب على درجات الحجاز على D بالنغمات العادية (D Eb F# G A Bb C#). البعد الكبير بين Eb وF# هو روح الحجاز — وانت بتعزف، اقف لحظة على الركوز D في الآخر وحسّ بالقفلة.
                    """,
                    kind: .guided(notes: [62, 63, 66, 67, 69, 67, 66, 63, 62,
                                          69, 70, 73, 74, 73, 70, 69, 67, 66, 63, 62],
                                  fingers: nil)),
            ]),
    ]
    }
}

// MARK: - Piano lesson views

struct PianoLessonView: View {
    let lesson: PianoLesson
    @Binding var selectedTab: AppTab
    @EnvironmentObject private var engine: AudioEngine
    @EnvironmentObject private var progress: PianoProgress
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(lesson.body)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)

                switch lesson.kind {
                case .info:
                    EmptyView()
                case .guided(let notes, let fingers):
                    GuidedNotesView(notes: notes, fingers: fingers)
                case .chord(let notes):
                    ChordLessonView(variants: [notes])
                case .chordVariants(let variants):
                    ChordLessonView(variants: variants)
                case .progression(let chords):
                    ProgressionLessonView(chords: chords)
                case .findNotes(let pitchClass, let name):
                    FindNotesView(pitchClass: pitchClass, name: name)
                case .maqamJump(let maqamID):
                    Button {
                        appState.openMaqamID = maqamID
                        selectedTab = .maqams
                    } label: {
                        Label("افتح صفحة المقام", systemImage: "arrow.right.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                case .scaleVsChordDemo:
                    ScaleVsChordDemoView()
                case .intervalDemo:
                    IntervalDemoView()
                case .majorMinorDemo:
                    MajorMinorDemoView()
                case .staffRead(let notes):
                    StaffReadView(notes: notes)
                case .staffQuiz:
                    StaffQuizView()
                case .scaleExplorer:
                    ScaleExplorerView()
                case .metronome:
                    MetronomeView()
                case .earNotes:
                    EarNotesView()
                case .chordExplorer:
                    ChordExplorerView()
                }

                Divider()

                Button {
                    progress.toggle(lesson.id)
                } label: {
                    Label(progress.isDone(lesson.id) ? "أنهيت الدرس ✓ (دوس للإلغاء)" : "علّم الدرس كمكتمل",
                          systemImage: progress.isDone(lesson.id) ? "checkmark.circle.fill" : "circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Two-octave chromatic keyboard (F3–F5), white and black keys,
/// English note names, with optional highlight / target / found
/// states for the guided lessons.
struct ChromaticKeyboard: View {
    var highlighted: Set<Int> = []
    var target: Int? = nil
    var found: Set<Int> = []
    var low: Int = 53
    var high: Int = 77
    let onTap: (Int) -> Void

    private var whites: [Int] { (low...high).filter { [0, 2, 4, 5, 7, 9, 11].contains($0 % 12) } }
    private var blacks: [Int] { (low...high).filter { [1, 3, 6, 8, 10].contains($0 % 12) } }

    var body: some View {
        GeometryReader { geo in
            let whiteW = geo.size.width / CGFloat(whites.count)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 1) {
                    ForEach(whites, id: \.self) { midi in
                        Button {
                            onTap(midi)
                        } label: {
                            VStack {
                                Spacer()
                                Text(Maqam.absoluteNoteName(absoluteCents: midi * 100))
                                    .font(.caption2)
                                    .fontWeight(.bold)
                                    .foregroundColor(.black)
                            }
                            .frame(width: whiteW - 1, height: 170)
                            .background(whiteColor(midi))
                            .overlay(Rectangle().stroke(Color.gray.opacity(0.45), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(blacks, id: \.self) { midi in
                    Button {
                        onTap(midi)
                    } label: {
                        Color.clear
                            .frame(width: whiteW * 0.62, height: 106)
                            .background(blackColor(midi))
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                    .offset(x: blackX(midi, whiteW: whiteW))
                }
            }
        }
        .frame(height: 170)
    }

    private func blackX(_ midi: Int, whiteW: CGFloat) -> CGFloat {
        let whitesBelow = whites.filter { $0 < midi }.count
        return CGFloat(whitesBelow) * whiteW - whiteW * 0.31
    }

    private func whiteColor(_ midi: Int) -> Color {
        if target == midi { return .green.opacity(0.65) }
        if found.contains(midi) { return .green.opacity(0.4) }
        if highlighted.contains(midi) { return .orange.opacity(0.55) }
        return .white
    }

    private func blackColor(_ midi: Int) -> Color {
        if target == midi { return .green }
        if found.contains(midi) { return .green.opacity(0.6) }
        if highlighted.contains(midi) { return .orange }
        return .black
    }
}

/// Tap-along practice: the next note lights up green; a correct
/// tap advances, a wrong tap counts a mistake but never blocks.
struct GuidedNotesView: View {
    let notes: [Int]
    let fingers: [Int]?
    var keyboardLow: Int = 53
    var keyboardHigh: Int = 77
    @EnvironmentObject private var engine: AudioEngine
    @State private var index: Int = 0
    @State private var mistakes: Int = 0
    @State private var micMode: Bool = false
    @State private var lastHeard: Int? = nil

    private var done: Bool { index >= notes.count }

    var body: some View {
        VStack(spacing: 12) {
            if done {
                Text("برافو! خلصت التسلسل كله 🎉")
                    .font(.headline)
                    .foregroundColor(.green)
                Text(mistakes == 0 ? "من غير ولا غلطة!" : "الغلطات: \(mistakes) — العبه تاني لحد ما يبقى نضيف.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                Text("النغمة \(index + 1) من \(notes.count)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let fingers = fingers, index < fingers.count {
                    Text("الإصبع \(fingers[index])")
                        .font(.title2)
                        .fontWeight(.bold)
                }
                Text("دوس على النغمة الخضراء")
                    .font(.subheadline)
            }

            ChromaticKeyboard(target: done ? nil : notes[index],
                              low: keyboardLow, high: keyboardHigh) { midi in
                engine.playTone(frequency: midiFrequency(midi))
                guard !done else { return }
                if midi == notes[index] {
                    index += 1
                } else {
                    mistakes += 1
                }
            }

            HStack {
                Button {
                    engine.playMidiSequence(notes, interval: 0.45)
                } label: {
                    Label("اسمع التسلسل", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.bordered)
                Button("من الأول") {
                    index = 0
                    mistakes = 0
                }
                .buttonStyle(.bordered)
            }

            Button {
                micMode.toggle()
                lastHeard = nil
                if micMode {
                    engine.startListening()
                } else {
                    engine.stopListening()
                }
            } label: {
                Label(micMode ? "إيقاف وضع البيانو الحقيقي" : "العب الدرس ده على بيانوك الحقيقي (بالمايك)",
                      systemImage: micMode ? "mic.slash.fill" : "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(micMode ? .red : .accentColor)

            if micMode {
                Text(lastHeard.map { "سمعتك عزفت: " + Maqam.absoluteNoteName(absoluteCents: $0 * 100) }
                     ?? "اعزف على بيانوك — أنا سامعك")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .onChange(of: engine.rawMidi) { raw in
            guard micMode, !done else { return }
            guard let raw = raw else {
                lastHeard = nil
                return
            }
            let snapped = Int(raw.rounded())
            let cents = (raw - Double(snapped)) * 100.0
            guard abs(cents) <= 45 else { return }
            if snapped == lastHeard { return }
            lastHeard = snapped
            if snapped == notes[index] {
                index += 1
            } else {
                mistakes += 1
            }
        }
        .onDisappear {
            if micMode {
                engine.stopListening()
                micMode = false
            }
        }
    }
}

/// One chord (or its inversions): see it on the keyboard, hear it
/// together and hear it broken (arpeggio).
struct ChordLessonView: View {
    let variants: [[Int]]
    @EnvironmentObject private var engine: AudioEngine
    @State private var variantIndex: Int = 0

    var body: some View {
        VStack(spacing: 12) {
            if variants.count > 1 {
                Picker("الشكل", selection: $variantIndex) {
                    ForEach(variants.indices, id: \.self) { index in
                        Text("الشكل \(index + 1)").tag(index)
                    }
                }
                .pickerStyle(.segmented)
            }

            Text("النغمات: " + variants[variantIndex]
                    .map { Maqam.absoluteNoteName(absoluteCents: $0 * 100) }
                    .joined(separator: " · "))
                .font(.headline)
                .environment(\.layoutDirection, .leftToRight)

            ChromaticKeyboard(highlighted: Set(variants[variantIndex])) { midi in
                engine.playTone(frequency: midiFrequency(midi))
            }

            HStack {
                Button {
                    engine.playChord(frequencies: variants[variantIndex].map { midiFrequency($0) })
                } label: {
                    Label("اسمع الكورد", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    let v = variants[variantIndex]
                    engine.playMidiSequence(v + Array(v.dropLast().reversed()), interval: 0.3)
                } label: {
                    Label("اسمعه مفكك", systemImage: "arrow.up.and.down")
                }
                .buttonStyle(.bordered)
            }

            ChordMicCheckView(notes: variants[variantIndex])
        }
    }
}

/// A chord progression: tap each chord to hear it and see it, or
/// play the whole sequence.
struct ProgressionLessonView: View {
    let chords: [(String, [Int])]
    @EnvironmentObject private var engine: AudioEngine
    @State private var current: Int? = nil

    var body: some View {
        VStack(spacing: 12) {
            ChromaticKeyboard(highlighted: current.map { Set(chords[$0].1) } ?? []) { midi in
                engine.playTone(frequency: midiFrequency(midi))
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 8) {
                ForEach(chords.indices, id: \.self) { index in
                    Button(chords[index].0) {
                        current = index
                        engine.playChord(frequencies: chords[index].1.map { midiFrequency($0) })
                    }
                    .buttonStyle(.bordered)
                    .background(current == index ? Color.orange.opacity(0.3) : Color.clear)
                    .cornerRadius(8)
                }
            }
            .environment(\.layoutDirection, .leftToRight)

            Button {
                Task { @MainActor in
                    for index in chords.indices {
                        current = index
                        engine.playChord(frequencies: chords[index].1.map { midiFrequency($0) },
                                         duration: 1.15)
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                    }
                }
            } label: {
                Label("اسمع الكل ورا بعض", systemImage: "play.circle.fill")
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// Find every instance of one note on the keyboard.
struct FindNotesView: View {
    let pitchClass: Int
    let name: String
    @EnvironmentObject private var engine: AudioEngine
    @State private var found: Set<Int> = []
    @State private var mistakes: Int = 0

    private var instances: [Int] { (53...77).filter { $0 % 12 == pitchClass } }
    private var done: Bool { found.count == instances.count }

    var body: some View {
        VStack(spacing: 12) {
            if done {
                Text("لقيتهم كلهم 🎉")
                    .font(.headline)
                    .foregroundColor(.green)
            } else {
                Text("لقيت \(found.count) من \(instances.count) — كمّل")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            ChromaticKeyboard(found: found) { midi in
                engine.playTone(frequency: midiFrequency(midi))
                if midi % 12 == pitchClass {
                    found.insert(midi)
                } else {
                    mistakes += 1
                }
            }
            if mistakes > 0 {
                Text("غلطات: \(mistakes)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

/// The scale-vs-chord demonstration: the same notes, horizontal
/// (a melody from a scale) versus vertical (a chord).
struct ScaleVsChordDemoView: View {
    @EnvironmentObject private var engine: AudioEngine

    var body: some View {
        VStack(spacing: 10) {
            Button {
                engine.playMidiSequence([60, 64, 67, 72], interval: 0.5)
            } label: {
                Label("النغمات ورا بعض — كده ده لحن", systemImage: "arrow.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                engine.playChord(frequencies: [60, 64, 67].map { midiFrequency($0) }, duration: 1.6)
            } label: {
                Label("نفس النغمات مع بعض — كده ده كورد", systemImage: "square.stack.3d.up.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Button {
                engine.playMidiSequence([60, 62, 64, 65, 67, 69, 71, 72,
                                         71, 69, 67, 65, 64, 62, 60], interval: 0.4)
            } label: {
                Label("وسلّم C الكبير كامل — الطريق كله", systemImage: "music.note.list")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}

/// Hear the building-block intervals: semitone, whole tone,
/// quarter tone, and the Hijaz three-quarter-tone gap.
struct IntervalDemoView: View {
    @EnvironmentObject private var engine: AudioEngine

    private func frequency(cents: Int) -> Double {
        440.0 * pow(2.0, (Double(cents) - 6900.0) / 1200.0)
    }

    private func playPair(_ first: Int, _ second: Int) {
        Task {
            engine.playTone(frequency: frequency(cents: first), duration: 0.7)
            try? await Task.sleep(nanoseconds: 650_000_000)
            engine.playTone(frequency: frequency(cents: second), duration: 0.9)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            Button("نصف تون: C ثم C#") { playPair(6000, 6100) }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            Button("تون كامل: C ثم D") { playPair(6000, 6200) }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            Button("ربع تون: C ثم C نصف دييز") { playPair(6000, 6050) }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            Button("بعد الحجاز: C ثم E نصف بيمول") { playPair(6000, 6350) }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
        }
    }
}

/// Major versus minor: one semitone in the middle note flips
/// the whole mood.
struct MajorMinorDemoView: View {
    @EnvironmentObject private var engine: AudioEngine
    @State private var current: [Int] = []

    var body: some View {
        VStack(spacing: 12) {
            ChromaticKeyboard(highlighted: Set(current)) { midi in
                engine.playTone(frequency: midiFrequency(midi))
            }
            HStack {
                Button {
                    current = [60, 64, 67]
                    engine.playChord(frequencies: current.map { midiFrequency($0) }, duration: 1.6)
                } label: {
                    Label("C الكبير — فرح", systemImage: "sun.max.fill")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    current = [60, 63, 67]
                    engine.playChord(frequencies: current.map { midiFrequency($0) }, duration: 1.6)
                } label: {
                    Label("C الصغير — حزن", systemImage: "cloud.rain.fill")
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Round 2 views (notation, scale explorer, metronome, ear training)

/// One natural note drawn on a treble staff. The note's vertical
/// position is its diatonic step (C4 = 0, each letter name +1);
/// staff lines sit on steps 2, 4, 6, 8, 10 (E G B D F).
struct StaffNoteView: View {
    let midi: Int

    private var step: Int {
        let table: [Int: Int] = [0: 0, 2: 1, 4: 2, 5: 3, 7: 4, 9: 5, 11: 6]
        let pitchClass = ((midi % 12) + 12) % 12
        let octave = midi / 12 - 1
        return (octave - 4) * 7 + (table[pitchClass] ?? 0)
    }

    var body: some View {
        let spacing: CGFloat = 11
        let noteY = CGFloat(10 - step) * spacing / 2
        ZStack(alignment: .topLeading) {
            VStack(spacing: spacing - 1) {
                ForEach(0..<5, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.primary.opacity(0.65))
                        .frame(height: 1)
                }
            }
            if step <= 0 {
                Rectangle()
                    .fill(Color.primary.opacity(0.65))
                    .frame(width: 28, height: 1)
                    .offset(x: 64, y: noteY)
            }
            Ellipse()
                .fill(Color.primary)
                .frame(width: 15, height: 11)
                .rotationEffect(.degrees(-15))
                .offset(x: 70, y: noteY - 5)
            if step < 6 {
                Rectangle()
                    .fill(Color.primary)
                    .frame(width: 1.6, height: 32)
                    .offset(x: 83.5, y: noteY - 30)
            } else {
                Rectangle()
                    .fill(Color.primary)
                    .frame(width: 1.6, height: 32)
                    .offset(x: 70, y: noteY + 2)
            }
        }
        .frame(height: 72)
        .padding(.horizontal, 8)
    }
}

/// Read notes off the staff and play them — no keyboard hints.
struct StaffReadView: View {
    let notes: [Int]
    @EnvironmentObject private var engine: AudioEngine
    @State private var index: Int = 0
    @State private var mistakes: Int = 0

    private var done: Bool { index >= notes.count }

    var body: some View {
        VStack(spacing: 12) {
            Text("مفتاح صول — اقرأ النغمة من المدرّج ودوس عليها")
                .font(.subheadline)
                .foregroundColor(.secondary)
            if done {
                Text("قريته كله صح 🎉")
                    .font(.headline)
                    .foregroundColor(.green)
                Text(mistakes == 0 ? "قراءة نضيفة من غير غلطات!" : "الغلطات: \(mistakes)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                StaffNoteView(midi: notes[index])
                    .background(Color.secondary.opacity(0.07))
                    .cornerRadius(8)
                Text("النغمة \(index + 1) من \(notes.count)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            ChromaticKeyboard { midi in
                engine.playTone(frequency: midiFrequency(midi))
                guard !done else { return }
                if midi == notes[index] {
                    index += 1
                } else {
                    mistakes += 1
                }
            }
            HStack {
                Button {
                    engine.playMidiSequence(notes, interval: 0.45)
                } label: {
                    Label("اسمع اللحن", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.bordered)
                Button("من الأول") {
                    index = 0
                    mistakes = 0
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Ten random staff notes — name each one on the keyboard.
struct StaffQuizView: View {
    @EnvironmentObject private var engine: AudioEngine
    private let pool = [60, 62, 64, 65, 67, 69, 71, 72, 74, 76]
    @State private var current: Int = 60
    @State private var answered: Int = 0
    @State private var score: Int = 0

    private var done: Bool { answered >= 10 }

    var body: some View {
        VStack(spacing: 12) {
            if done {
                Text("النتيجة: \(score) من ١٠")
                    .font(.title3)
                    .fontWeight(.bold)
                Text(score >= 8 ? "قارئ نوتة بجد 👏" : "كمّل تدريب — القراءة بتيجي بالتكرار.")
                    .foregroundColor(.secondary)
                Button("العب تاني") {
                    answered = 0
                    score = 0
                    current = pool.randomElement() ?? 60
                }
                .buttonStyle(.borderedProminent)
            } else {
                StaffNoteView(midi: current)
                    .background(Color.secondary.opacity(0.07))
                    .cornerRadius(8)
                Text("الجولة \(answered + 1) من ١٠ — نتيجتك \(score)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                ChromaticKeyboard { midi in
                    engine.playTone(frequency: midiFrequency(midi))
                    if midi == current { score += 1 }
                    answered += 1
                    if !done {
                        var next = pool.randomElement() ?? 60
                        while next == current {
                            next = pool.randomElement() ?? 60
                        }
                        current = next
                    }
                }
            }
        }
        .onAppear {
            current = pool.randomElement() ?? 60
        }
    }
}

/// Every scale from every root: pick a root and a type (major,
/// natural / harmonic / melodic minor) and practice it tap-along
/// on a keyboard range wide enough for all twelve roots.
struct ScaleExplorerView: View {
    @State private var root: Int = 60
    @State private var typeIndex: Int = 0
    private let typeNames = ["كبير", "صغير طبيعي", "صغير هارموني", "صغير ميلودي"]

    private func sequence() -> [Int] {
        let upPatterns = [
            [0, 2, 4, 5, 7, 9, 11, 12],
            [0, 2, 3, 5, 7, 8, 10, 12],
            [0, 2, 3, 5, 7, 8, 11, 12],
            [0, 2, 3, 5, 7, 9, 11, 12],
        ]
        let up = upPatterns[typeIndex].map { root + $0 }
        let downOffsets = typeIndex == 3 ? [0, 2, 3, 5, 7, 8, 10, 12] : upPatterns[typeIndex]
        let down = downOffsets.reversed().map { root + $0 }
        return up + Array(down.dropFirst())
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("الجذر", selection: $root) {
                    ForEach(60...71, id: \.self) { midi in
                        Text(Maqam.absoluteNoteName(absoluteCents: midi * 100)).tag(midi)
                    }
                }
                .pickerStyle(.menu)
                Picker("النوع", selection: $typeIndex) {
                    ForEach(typeNames.indices, id: \.self) { index in
                        Text(typeNames[index]).tag(index)
                    }
                }
                .pickerStyle(.menu)
            }
            GuidedNotesView(notes: sequence(), fingers: nil,
                            keyboardLow: 59, keyboardHigh: 83)
                .id(root * 10 + typeIndex)
        }
    }
}

/// Metronome control: BPM slider + start/stop. The click stops
/// itself when the lesson is left.
struct MetronomeView: View {
    @EnvironmentObject private var engine: AudioEngine
    @State private var bpm: Double = 72
    @State private var playing: Bool = false

    var body: some View {
        VStack(spacing: 14) {
            Text("\(Int(bpm)) BPM")
                .font(.title2)
                .fontWeight(.bold)
                .environment(\.layoutDirection, .leftToRight)
            Slider(value: $bpm, in: 40...160, step: 1)
            Button {
                playing.toggle()
                if playing {
                    engine.startMetronome(bpm: bpm)
                } else {
                    engine.stopMetronome()
                }
            } label: {
                Label(playing ? "إيقاف" : "تشغيل",
                      systemImage: playing ? "stop.circle.fill" : "play.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Text("ابدأ أي تمرين بسرعة تقدر تعزفه فيها من غير غلطات، وزوّد ٥ كل ما يثبت.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .onChange(of: bpm) { newValue in
            if playing { engine.startMetronome(bpm: newValue) }
        }
        .onDisappear {
            engine.stopMetronome()
        }
    }
}

/// Ear training: hear a note from the C major scale and find it
/// on the keyboard by ear alone. Ten rounds.
struct EarNotesView: View {
    @EnvironmentObject private var engine: AudioEngine
    private let pool = [60, 62, 64, 65, 67, 69, 71, 72]
    @State private var current: Int = 60
    @State private var round: Int = 1
    @State private var score: Int = 0
    @State private var feedback: String? = nil

    private var done: Bool { round > 10 }

    private func playCurrent() {
        engine.playTone(frequency: midiFrequency(current), duration: 0.9)
    }

    private func nextRound() {
        round += 1
        feedback = nil
        if !done {
            current = pool.randomElement() ?? 60
            playCurrent()
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if done {
                Text("النتيجة: \(score) من ١٠")
                    .font(.title3)
                    .fontWeight(.bold)
                Text(score >= 8 ? "ودنك بقت تعرف الطريق لوحدها 👏" : "الودن بتتبني بالتكرار — العبها تاني بكرة.")
                    .foregroundColor(.secondary)
                Button("العب تاني") {
                    round = 1
                    score = 0
                    feedback = nil
                    current = pool.randomElement() ?? 60
                    playCurrent()
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("الجولة \(round) من ١٠ — نتيجتك \(score)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Button {
                    playCurrent()
                } label: {
                    Label("اسمع النغمة", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.borderedProminent)
                if let feedback = feedback {
                    Text(feedback)
                        .font(.headline)
                    Button("النغمة الجاية") { nextRound() }
                        .buttonStyle(.bordered)
                } else {
                    ChromaticKeyboard { midi in
                        engine.playTone(frequency: midiFrequency(midi))
                        let name = Maqam.absoluteNoteName(absoluteCents: current * 100)
                        if midi == current {
                            score += 1
                            feedback = "صح! دي كانت " + name
                        } else {
                            feedback = "مش دي — دي كانت " + name
                        }
                    }
                }
            }
        }
        .onAppear {
            current = pool.randomElement() ?? 60
        }
    }
}

// MARK: - Round 3 views (chord dictionary, real-piano listening)

/// The full chord dictionary: every common chord type from every
/// root — 16 types × 12 roots = 192 chords, built from formulas,
/// shown on the keyboard and playable whole or broken.
struct ChordExplorerViewLegacy: View {
    @EnvironmentObject private var engine: AudioEngine
    @State private var rootIndex: Int = 7   // C
    @State private var typeIndex: Int = 0   // major

    private let roots: [(String, Int)] = [
        ("C", 60), ("Db", 61), ("D", 62), ("Eb", 63), ("E", 64), ("F", 65),
        ("F#", 66), ("G", 67), ("Ab", 68), ("A", 69), ("Bb", 58), ("B", 59),
    ]
    private let types: [(String, String, [Int])] = [
        ("كبير", "", [0, 4, 7]),
        ("صغير", "m", [0, 3, 7]),
        ("باور (خامسة بس)", "5", [0, 7]),
        ("معلّق ٢", "sus2", [0, 2, 7]),
        ("معلّق ٤", "sus4", [0, 5, 7]),
        ("منقوص", "dim", [0, 3, 6]),
        ("منقوص سباعي", "dim7", [0, 3, 6, 9]),
        ("مزاد", "aug", [0, 4, 8]),
        ("سادس", "6", [0, 4, 7, 9]),
        ("سادس صغير", "m6", [0, 3, 7, 9]),
        ("سابعة مسيطرة", "7", [0, 4, 7, 10]),
        ("سابعة كبيرة", "maj7", [0, 4, 7, 11]),
        ("سابعة صغيرة", "m7", [0, 3, 7, 10]),
        ("صغير بسابعة كبيرة", "m(maj7)", [0, 3, 7, 11]),
        ("نصف منقوص", "m7b5", [0, 3, 6, 10]),
        ("مضاف التاسعة", "add9", [0, 4, 7, 14]),
    ]

    private var notes: [Int] {
        types[typeIndex].2.map { roots[rootIndex].1 + $0 }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("الجذر", selection: $rootIndex) {
                    ForEach(roots.indices, id: \.self) { index in
                        Text(roots[index].0).tag(index)
                    }
                }
                .pickerStyle(.menu)
                Picker("النوع", selection: $typeIndex) {
                    ForEach(types.indices, id: \.self) { index in
                        Text(types[index].0).tag(index)
                    }
                }
                .pickerStyle(.menu)
            }

            Text(roots[rootIndex].0 + types[typeIndex].1)
                .font(.largeTitle)
                .fontWeight(.bold)
                .environment(\.layoutDirection, .leftToRight)
            Text("النغمات: " + notes
                    .map { Maqam.absoluteNoteName(absoluteCents: $0 * 100) }
                    .joined(separator: " · "))
                .font(.headline)
                .environment(\.layoutDirection, .leftToRight)

            ChromaticKeyboard(highlighted: Set(notes), low: 53, high: 83) { midi in
                engine.playTone(frequency: midiFrequency(midi))
            }

            HStack {
                Button {
                    engine.playChord(frequencies: notes.map { midiFrequency($0) })
                } label: {
                    Label("اسمع الكورد", systemImage: "speaker.wave.2.fill")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    engine.playMidiSequence(notes + Array(notes.dropLast().reversed()),
                                            interval: 0.3)
                } label: {
                    Label("اسمعه مفكك", systemImage: "arrow.up.and.down")
                }
                .buttonStyle(.bordered)
            }

            ChordMicCheckView(notes: notes)
        }
    }
}

/// Play your real piano and the app names what it hears, live.
/// The tracker is monophonic: it reads the clearest single note,
/// which the caption states honestly.
struct PianoListenView: View {
    @EnvironmentObject private var engine: AudioEngine
    @State private var listening: Bool = false

    private var detected: (name: String, cents: Double)? {
        guard listening, let raw = engine.rawMidi else { return nil }
        let snapped = Int(raw.rounded())
        return (Maqam.absoluteNoteName(absoluteCents: snapped * 100),
                (raw - Double(snapped)) * 100.0)
    }

    var body: some View {
        VStack(spacing: 10) {
            Text("اسمع لعبي — على بيانوك الحقيقي")
                .font(.headline)
            if listening {
                if let note = detected {
                    Text(note.name)
                        .font(.system(size: 44, weight: .bold))
                        .environment(\.layoutDirection, .leftToRight)
                    Text(abs(note.cents) < 12
                         ? "مظبوطة ✅"
                         : (note.cents > 0
                            ? "حادّة \(Int(note.cents)) سنت"
                            : "واطية \(Int(-note.cents)) سنت"))
                        .font(.subheadline)
                        .foregroundColor(abs(note.cents) < 12 ? .green : .orange)
                        .environment(\.layoutDirection, .leftToRight)
                } else {
                    Text("سامعك... اعزف نغمة")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            }
            Button {
                listening.toggle()
                if listening {
                    engine.startListening()
                } else {
                    engine.stopListening()
                }
            } label: {
                Label(listening ? "وقف السماع" : "شغّل المايك واسمع لعبي",
                      systemImage: listening ? "mic.slash.fill" : "mic.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(listening ? .red : .accentColor)
            Text("بيسمع أوضح نغمة واحدة في المرة — لو عزفت كورد على بيانوك هيقرأ أوضح نغمة فيه، مش الكورد كله. ونفس الوضع ده موجود جوه كل درس موجّه: فعّله من زرار «العب الدرس على بيانوك الحقيقي» والعب الدرس على بيانوك بدل الكيبورد.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .onDisappear {
            if listening {
                engine.stopListening()
                listening = false
            }
        }
    }
}

/// Chord check with the microphone: the tracker hears one note
/// at a time, so the learner plays the chord BROKEN (arpeggio)
/// on their real piano, in any order, and the app ticks off each
/// chord note as it hears it until the chord is complete.
struct ChordMicCheckView: View {
    let notes: [Int]
    @EnvironmentObject private var engine: AudioEngine
    @State private var listening: Bool = false
    @State private var heard: Set<Int> = []
    @State private var lastHeard: Int? = nil
    @State private var fullMode: Bool = false

    private var targetClasses: Set<Int> { Set(notes.map { $0 % 12 }) }
    private var done: Bool { !notes.isEmpty && targetClasses.isSubset(of: heard) }

    var body: some View {
        VStack(spacing: 10) {
            Divider()
            Text("اتأكد من الكورد على بيانوك الحقيقي")
                .font(.subheadline)
                .fontWeight(.bold)
            Picker("الطريقة", selection: $fullMode) {
                Text("مفكك — دقيق").tag(false)
                Text("كورد كامل — تجريبي").tag(true)
            }
            .pickerStyle(.segmented)
            Text(fullMode
                 ? "اعزف الكورد كله في ضربة واحدة وسيبه يرن ثانيتين. القراءة الطيفية ممكن تتلخبط مع هارمونيكس النغمات وصدى الأوضة — لو لخبطت، ارجع للمفكك الدقيق."
                 : "اعزف نغمات الكورد واحدة ورا التانية (مفكك) بأي ترتيب — هعلّم على كل نغمة أسمعها لحد ما الكورد يكمل، حتى لو النغمة اللي قبلها لسه بترنّ.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                ForEach(notes, id: \.self) { note in
                    Text(Maqam.absoluteNoteName(absoluteCents: note * 100))
                        .font(.headline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(heard.contains(note % 12)
                                    ? Color.green.opacity(0.5) : Color.secondary.opacity(0.15))
                        .cornerRadius(8)
                }
            }
            .environment(\.layoutDirection, .leftToRight)

            if done {
                Text("برافو — الكورد كله اتسمع صح 🎉")
                    .font(.headline)
                    .foregroundColor(.green)
            }

            HStack {
                Button {
                    listening.toggle()
                    lastHeard = nil
                    if listening {
                        engine.startListening()
                    } else {
                        engine.stopListening()
                    }
                } label: {
                    Label(listening ? "وقف السماع" : (fullMode ? "شغّل المايك واعزف الكورد كامل" : "شغّل المايك واعزف الكورد مفكك"),
                          systemImage: listening ? "mic.slash.fill" : "mic.fill")
                }
                .buttonStyle(.bordered)
                .tint(listening ? .red : .accentColor)
                if !heard.isEmpty {
                    Button("من الأول") { heard = [] }
                        .buttonStyle(.bordered)
                }
            }
        }
        .onChange(of: engine.rawMidi) { raw in
            guard listening, !fullMode else { return }
            guard let raw = raw else {
                lastHeard = nil
                return
            }
            let snapped = Int(raw.rounded())
            let cents = (raw - Double(snapped)) * 100.0
            guard abs(cents) <= 45, snapped != lastHeard else { return }
            lastHeard = snapped
            if targetClasses.contains(snapped % 12) {
                heard.insert(snapped % 12)
            }
        }
        .onChange(of: engine.detectedChordClasses) { classes in
            // Both modes accept spectral detections: on a real
            // piano the previous note is still ringing when the
            // next one is struck, and the monophonic tracker
            // alone stays locked on the ringing note and never
            // registers the new one.
            guard listening else { return }
            heard.formUnion(classes.intersection(targetClasses))
        }
        .onDisappear {
            if listening {
                engine.stopListening()
                listening = false
            }
        }
    }
}

/// The chord dictionary organized by root, the way the learner
/// asked for it: every chord of A listed together (major, minor,
/// 7, 5, every type), then every chord of B the same way, and so
/// on through all twelve roots. Every chord opens its OWN page
/// (ChordDetailView) with its shape on the keyboard, its sound
/// and its microphone check — each chord by itself, not a bare
/// list of letters.
struct ChordExplorerView: View {

    private let roots: [(String, Int)] = [
        ("A", 57), ("Bb", 58), ("B", 59), ("C", 60), ("Db", 61), ("D", 62),
        ("Eb", 63), ("E", 64), ("F", 65), ("F#", 66), ("G", 67), ("Ab", 68),
    ]
    private let types: [(String, String, [Int], String)] = [
        ("كبير", "", [0, 4, 7], "كورد البيت والراحة — بداية ونهاية معظم الأغاني، وإحساسه مبهج ومستقر."),
        ("صغير", "m", [0, 3, 7], "التعبير الحزين الهادي — أساس الأغاني الصغيرة، والمقامات الحزينة لما تتصاحب بكوردات."),
        ("باور (خامسة بس)", "5", [0, 7], "قوة من غير ما يحدد كبير ولا صغير — روك وبدايات قوية وانتقالات حماسية."),
        ("معلّق ٢", "sus2", [0, 2, 7], "بديل ناعم ومفتوح للكورد الكبير — مقدمات هادية وخلفية مريحة."),
        ("معلّق ٤", "sus4", [0, 5, 7], "بيعلّق السمع وبيطلب يتحل على الكبير — حلو قبل نهاية الجمل الموسيقية."),
        ("منقوص", "dim", [0, 3, 6], "كورد عبور سريع بيدي قلق وتوتر — بيعدي بين كوردين ومش بيقعد عليه."),
        ("منقوص سباعي", "dim7", [0, 3, 6, 9], "توتر درامي — انتقالات وتحويلات بين السلالم والمقامات، ولمسات الأغاني القديمة."),
        ("مزاد", "aug", [0, 4, 8], "إحساس حالم بيشد لقدام — عبور بين الكبير والكورد اللي بعده."),
        ("سادس", "6", [0, 4, 7, 9], "كبير بطعم حلو قديم — نهايات الأغاني الكلاسيكية والجاز الخفيف."),
        ("سادس صغير", "m6", [0, 3, 7, 9], "صغير بدفء وكلاسيكية — نهايات الأغاني الحزينة ولمسة جاز على الصغير."),
        ("سابعة مسيطرة", "7", [0, 4, 7, 10], "أهم كورد شدّ في المزيكا — بيطلب يتحل على كورد البيت، وهو قلب البلوز والتتابعات."),
        ("سابعة كبيرة", "maj7", [0, 4, 7, 11], "كبير حالم وناعم — جاز وبوب هادي وأغاني رومانسية."),
        ("سابعة صغيرة", "m7", [0, 3, 7, 10], "صغير ناعم ومرن — فانك وسول، وكورد ii في تتابع ii–V–I."),
        ("صغير بسابعة كبيرة", "m(maj7)", [0, 3, 7, 11], "صغير فخم وغامض — لمسة جاز على كورد البيت الصغير ونهايات مميزة."),
        ("نصف منقوص", "m7b5", [0, 3, 6, 10], "كورد ii في السلالم الصغيرة — بيجهّز للسابعة المسيطرة في التتابعات الحزينة."),
        ("مضاف التاسعة", "add9", [0, 4, 7, 14], "كبير أغنى وأوسع — البوب الحديث والمقدمات، امتلاء من غير تعقيد الجاز."),
    ]

    private func chordNotes(root: Int, type: Int) -> [Int] {
        types[type].2.map { roots[root].1 + $0 }
    }

    private func symbol(root: Int, type: Int) -> String {
        roots[root].0 + types[type].1
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("كل كوردات كل جذر تحت بعض — ودوس على أي كورد يفتح صفحته لوحده: شكله على الكيبورد، واسمعه، واتأكد منه بالمايك.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(roots.indices, id: \.self) { rootIndex in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(roots[rootIndex].0)
                            .font(.title2)
                            .fontWeight(.bold)
                            .environment(\.layoutDirection, .leftToRight)
                        ForEach(types.indices, id: \.self) { typeIndex in
                            NavigationLink {
                                ChordDetailView(
                                    symbol: symbol(root: rootIndex, type: typeIndex),
                                    typeName: types[typeIndex].0,
                                    notes: chordNotes(root: rootIndex, type: typeIndex),
                                    usage: types[typeIndex].3)
                            } label: {
                                HStack {
                                    Text(symbol(root: rootIndex, type: typeIndex))
                                        .fontWeight(.medium)
                                        .frame(width: 92, alignment: .leading)
                                    Text(chordNotes(root: rootIndex, type: typeIndex)
                                            .map { Maqam.absoluteNoteName(absoluteCents: $0 * 100) }
                                            .joined(separator: " · "))
                                        .foregroundColor(.secondary)
                                        .font(.subheadline)
                                    Spacer()
                                    Text(types[typeIndex].0)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Image(systemName: "chevron.left")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }
            }
        }
    }
}

/// One chord on its own page — the way the learner asked for
/// the dictionary to work: the chord by itself, its shape lit
/// on the keyboard, its notes, when it is used, buttons to hear
/// it whole and broken, and the microphone check for this
/// chord alone on his real piano.
struct ChordDetailView: View {
    let symbol: String
    let typeName: String
    let notes: [Int]
    let usage: String
    @EnvironmentObject private var engine: AudioEngine

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(symbol)
                    .font(.system(size: 44, weight: .bold))
                    .environment(\.layoutDirection, .leftToRight)

                Text(typeName)
                    .font(.headline)
                    .foregroundColor(.secondary)

                Text(notes.map { Maqam.absoluteNoteName(absoluteCents: $0 * 100) }
                        .joined(separator: " · "))
                    .font(.title3)
                    .environment(\.layoutDirection, .leftToRight)

                Text("امتى بنستخدمه: " + usage)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                ChromaticKeyboard(highlighted: Set(notes), low: 53, high: 83) { midi in
                    engine.playTone(frequency: midiFrequency(midi))
                }

                HStack {
                    Button {
                        engine.playChord(frequencies: notes.map { midiFrequency($0) })
                    } label: {
                        Label("اسمع الكورد", systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        engine.playMidiSequence(notes + Array(notes.dropLast().reversed()),
                                                interval: 0.35)
                    } label: {
                        Label("اسمعه مفكك", systemImage: "arrow.up.and.down")
                    }
                    .buttonStyle(.bordered)
                }

                ChordMicCheckView(notes: notes)
            }
            .padding()
        }
        .navigationTitle(symbol)
        .navigationBarTitleDisplayMode(.inline)
    }
}
