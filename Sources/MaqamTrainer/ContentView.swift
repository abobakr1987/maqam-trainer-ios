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
                    """,
                    kind: .chord(notes: [60, 64, 67])),
                PianoLesson(
                    id: "p3-2", title: "كورد A الصغير",
                    body: """
                    الكورد الصغير بيتبني بنفس الطريقة من السلّم الصغير: A وC وE. لاحظ إحساسه أهدى وأحزن من C الكبير، مع إن الفرق الحقيقي في البناء نصف تون في النغمة الوسطانية.
                    """,
                    kind: .chord(notes: [69, 72, 76])),
                PianoLesson(
                    id: "p3-3", title: "كوردا F وG — رفقاء C الدائمين",
                    body: """
                    في أي سلّم، أهم ٣ كوردات هي اللي بتتبني على الدرجات ١ و٤ و٥ — وبتتسّمى بأرقام رومانية I وIV وV. في سلّم C: الكوردات C وF وG، وبأي ترتيب فيهم تقدر تصاحب أغاني كاملة.

                    الدرس ده فيه F (F وA وC)، وكورد G في الدرس اللي بعده ضمن التتابع.
                    """,
                    kind: .chord(notes: [65, 69, 72])),
                PianoLesson(
                    id: "p3-4", title: "انقلابات الكورد",
                    body: """
                    نفس نغمات الكورد بس بترتيب مختلف: مرة C تحت، ومرة E تحت، ومرة G تحت. الكورد هو هو واسمه هو هو، بس «الشكل» اتغيّر — وده اللي بيخلي الانتقال بين الكوردات ناعم بدل القفزات.

                    جرّب الأشكال التلاتة واسمع إن الإحساس واحد تقريبًا.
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
    let onTap: (Int) -> Void

    private let low = 53
    private let high = 77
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
    @EnvironmentObject private var engine: AudioEngine
    @State private var index: Int = 0
    @State private var mistakes: Int = 0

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

            ChromaticKeyboard(target: done ? nil : notes[index]) { midi in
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
